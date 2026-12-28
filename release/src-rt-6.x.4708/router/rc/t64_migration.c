/*
 * Tomato64 migration build - Netgear R7000 (and R6900/R6700v1, same board),
 * Netgear R8000 (and R7900, same board) and Netgear R6400 (and R6400v2,
 * R6700v3 and XR300, same flash layout).
 *
 * This FreshTomato build is the stepping stone to Tomato64. Its kernel grows
 * the "linux" partition to 124 MB (0x200000-0x7E00000), right over the
 * factory board_data block CFE reads on every boot (board ID, MACs, radio
 * calibration): 0x2200000 on the R7000, 0x2600000 on the R8000. Once
 * Tomato64 is written there, that block is gone, so this module:
 *
 *  - copies the factory board_data (mtd "board_data_orig") to mtd
 *    "board_data" (0x7E00000) while it is still intact. Tomato64's
 *    bcm47xxpart parser finds the copy by its MPFR magic and leaves it alone;
 *  - on the way back from Tomato64, writes the copy back to the factory
 *    location so CFE and stock FreshTomato find the real board_data again;
 *  - repairs board_id, et0macaddr and the radio SROM/calibration set in
 *    nvram if they are missing or were seeded from a destroyed board_data
 *    (e.g. after a CFE nvram erase), using the copy as the source;
 *  - sets bypass_board_id=1 so CFE's NMRP/TFTP recovery accepts a normal
 *    FreshTomato .chk even though board_data no longer matches.
 *
 * The R6400 family needs no copy: its factory board_data is at 0x7200000, far
 * above the end of a Tomato64 image. The "linux" partition grows only up to
 * there (0x200000-0x7200000), and Tomato64's bcm47xxpart ends its firmware
 * partition at the factory block. So CFE always finds the real board_data, and
 * its recovery accepts a normal FreshTomato .chk without bypass_board_id. Only
 * the nvram repairs apply (.in_place below).
 *
 * Runs every boot from sysinit, before init_nvram(). Every step is a no-op
 * when there is nothing to do.
 *
 * "t64-status" (t64_status_main() below) checks the result without changing
 * anything. The Upgrade page shows it, so the user can see whether it is safe
 * to install Tomato64.
 */

#include "rc.h"

#include <stdarg.h>
#include <fcntl.h>
#include <sys/ioctl.h>
#include <mtd/mtd-user.h>

#define BD_ID_LEN	64
#define BD_MAC0_OFF	0x40
#define BD_MPFR_OFF	0x100
#define T64_MIGRATION_LOG	"/tmp/t64-migration.log"
#define TRX_MAGIC_HDR0	0x30524448	/* "HDR0" */
#define LINUX_START	0x200000	/* the "linux" partition starts here on all boards */
#define BD_COPY_OFF	0x7E00000	/* the board_data copy, right after the expanded "linux" */

/*
 * Per-board facts. bd_size must match the kernel's board_data and
 * board_data_orig partitions (board_ns.c), and bd_orig the factory offset
 * CFE reads. The firmware written by "linux" must end below bd_orig before
 * the factory block may be written back: fw_max = bd_orig - LINUX_START.
 */
struct t64_board {
	const char *name;
	const char *boardtype;		/* boardnum 32 + this + boardrev */
	const char *boardrev;
	const char *id_prefix;		/* board_data starts with this board ID */
	const char *ids[6];		/* board IDs CFE may legitimately seed */
	unsigned int bd_orig;		/* factory board_data offset */
	unsigned int bd_size;		/* board_data partition size */
	int in_place;			/* Tomato64 leaves bd_orig alone: no copy, "board_data" is the factory block */
	const char *et_macs[3];		/* nvram MACs to repair from board_data 0x40 */
	const char *radio_macs[4];	/* derived per-radio MACs, rebuilt by the model defaults */
	const char *srom_check[4];	/* SROM vars that must exist for every radio */
};

static const struct t64_board t64_boards[] = {
	{
		.name = "R7000",
		.boardtype = "0x0665",
		.boardrev = "0x1301",
		.id_prefix = "U12H270T",
		.ids = { "U12H270T00_NETGEAR", "U12H270T10_NETGEAR", "U12H270T11_NETGEAR", NULL },
		.bd_orig = 0x2200000,
		.bd_size = 0x40000,
		.et_macs = { "et0macaddr", NULL },
		.radio_macs = { "pci/1/1/macaddr", "pci/2/1/macaddr", NULL },
		.srom_check = { "pci/1/1/sromrev", "pci/2/1/sromrev", NULL },
	},
	{
		/* GMAC3 board: CFE seeds et2macaddr, FreshTomato copies it to et0macaddr */
		.name = "R8000",
		.boardtype = "0x0665",
		.boardrev = "0x1101",
		.id_prefix = "U12H315T",
		.ids = { "U12H315T00_NETGEAR", "U12H315T30_NETGEAR", NULL },
		.bd_orig = 0x2600000,
		.bd_size = 0x80000,
		.et_macs = { "et2macaddr", "et0macaddr", NULL },
		.radio_macs = { "0:macaddr", "1:macaddr", "2:macaddr", NULL },
		.srom_check = { "0:sromrev", "1:sromrev", "2:sromrev", NULL },
	},
	{
		/* R6400 (T00), R6400v2 (T20, T30), R6700v3 (T77), XR300 (T78) */
		.name = "R6400",
		.boardtype = "0x0646",
		.boardrev = "0x1601",
		.id_prefix = "U12H332T",
		.ids = { "U12H332T00_NETGEAR", "U12H332T20_NETGEAR", "U12H332T30_NETGEAR",
		         "U12H332T77_NETGEAR", "U12H332T78_NETGEAR", NULL },
		.bd_orig = 0x7200000,
		.bd_size = 0x80000,
		.in_place = 1,
		.et_macs = { "et0macaddr", NULL },
		.radio_macs = { "pci/1/1/macaddr", "pci/2/1/macaddr", NULL },
		.srom_check = { "pci/1/1/sromrev", "pci/2/1/sromrev", NULL },
	},
};

static const struct t64_board *board;

/* Runs before syslogd: report on the console and in a file the user can cat */
static void t64log(const char *fmt, ...)
{
	char msg[256];
	va_list ap;
	FILE *fp;

	va_start(ap, fmt);
	vsnprintf(msg, sizeof(msg), fmt, ap);
	va_end(ap);

	fprintf(stderr, "t64-migration: %s\n", msg);
	if ((fp = fopen(T64_MIGRATION_LOG, "a")) != NULL) {
		fprintf(fp, "%s\n", msg);
		fclose(fp);
	}
}

static const struct t64_board *find_board(void)
{
	unsigned int i;

	if (!nvram_match("boardnum", "32"))
		return NULL;

	for (i = 0; i < sizeof(t64_boards) / sizeof(t64_boards[0]); i++) {
		if (nvram_match("boardtype", (char *)t64_boards[i].boardtype) &&
		    nvram_match("boardrev", (char *)t64_boards[i].boardrev))
			return &t64_boards[i];
	}

	return NULL;
}

/* A real Netgear board_data block: this board's ID prefix and the MPFR block */
static int bd_valid(const unsigned char *buf)
{
	return ((memcmp(buf, board->id_prefix, strlen(board->id_prefix)) == 0) &&
	        (memcmp(buf + BD_MPFR_OFF, "MPFR", 4) == 0));
}

static int mtd_read_at(const char *name, off_t off, unsigned char *buf, size_t len)
{
	char dev[32];
	int mtd, fd;
	ssize_t n;

	if ((mtd = getMTD(name)) < 0)
		return -1;

	snprintf(dev, sizeof(dev), "/dev/mtd%dro", mtd);
	if ((fd = open(dev, O_RDONLY)) < 0)
		return -1;

	n = -1;
	if (lseek(fd, off, SEEK_SET) == off)
		n = read(fd, buf, len);
	close(fd);

	return (n == (ssize_t)len) ? 0 : -1;
}

static int bd_read(const char *name, unsigned char *buf)
{
	return mtd_read_at(name, 0, buf, board->bd_size);
}

/*
 * Is it safe to write the factory location (mtd "board_data_orig")? It lies
 * inside the expanded "linux" partition, so the running firmware must end
 * before it: its TRX length must be at most bd_orig - 0x200000.
 *
 * Bad blocks: bcm_nflash maps each access by its absolute address, not by the
 * mtd device used. Writes and erases at bd_orig resolve to "linux" and skip
 * bad blocks counted from 0x200000; reads resolve to "board_data_orig" and
 * count from bd_orig. With a bad block in between, bd_write() erases and
 * writes the two blocks after the real ones, which lie past the running
 * firmware (written with the same "linux" mapping), and its read-back verify
 * fails. So the restore fails safely instead of landing in the wrong place.
 */
static int fw_ends_below_board_data(void)
{
	uint32_t hdr[2];

	if (mtd_read_at("linux", 0, (unsigned char *)hdr, sizeof(hdr)) != 0)
		return 0;
	if ((hdr[0] != TRX_MAGIC_HDR0) || (hdr[1] == 0) || (hdr[1] > board->bd_orig - LINUX_START)) {
		t64log("running firmware TRX length 0x%x reaches 0x%x - not restoring", hdr[1], board->bd_orig);
		return 0;
	}

	return 1;
}

/* Erase and write a board_data partition (2 or 4 128K blocks), then verify */
static int bd_write(const char *name, const unsigned char *buf)
{
	char dev[32];
	unsigned char *chk;
	mtd_info_t mi;
	erase_info_t ei;
	loff_t off;
	int mtd, fd, ret = -1;

	if ((mtd = getMTD(name)) < 0)
		return -1;

	snprintf(dev, sizeof(dev), "/dev/mtd%d", mtd);
	if ((fd = open(dev, O_RDWR)) < 0)
		return -1;

	if ((ioctl(fd, MEMGETINFO, &mi) != 0) || (mi.size < board->bd_size) || (mi.erasesize == 0))
		goto out;

	/*
	 * Refuse to work around bad blocks: the copy must sit at a fixed place.
	 * The bcm_nflash driver has no block_isbad (the ioctl returns
	 * -EOPNOTSUPP) and skips bad blocks itself on erase, read and write, so
	 * a copy can only end up shifted by a block - still found by Tomato64's
	 * bcm47xxpart, which looks for the MPFR magic block by block. Only a
	 * positive answer means "bad".
	 */
	for (off = 0; off < board->bd_size; off += mi.erasesize) {
		if (ioctl(fd, MEMGETBADBLOCK, &off) > 0) {
			t64log("bad block in %s at +0x%llx, not writing", name, (unsigned long long)off);
			goto out;
		}
	}

	for (ei.start = 0; ei.start < board->bd_size; ei.start += mi.erasesize) {
		ei.length = mi.erasesize;
		if (ioctl(fd, MEMERASE, &ei) != 0)
			goto out;
	}

	if ((lseek(fd, 0, SEEK_SET) != 0) || (write(fd, buf, board->bd_size) != (ssize_t)board->bd_size))
		goto out;

	if ((chk = malloc(board->bd_size)) == NULL)
		goto out;
	if ((lseek(fd, 0, SEEK_SET) == 0) && (read(fd, chk, board->bd_size) == (ssize_t)board->bd_size) && (memcmp(chk, buf, board->bd_size) == 0))
		ret = 0;
	free(chk);

out:
	close(fd);
	return ret;
}

/* MACs CFE produces from defaults or from a destroyed board_data */
static int bad_mac(const char *mac)
{
	return ((!mac) || (strlen(mac) != 17) ||
	        (strncasecmp(mac, "00:90:4c", 8) == 0) ||
	        (strcasecmp(mac, "00:00:00:00:00:00") == 0) ||
	        (strcasecmp(mac, "00:ff:ff:ff:ff:ff") == 0) ||
	        (strcasecmp(mac, "ff:ff:ff:ff:ff:ff") == 0));
}

static int set_if_changed(const char *name, const char *value)
{
	if (nvram_match((char *)name, (char *)value))
		return 0;

	t64log("%s %s -> %s", name, nvram_safe_get(name), value);
	nvram_set(name, value);

	return 1;
}

/*
 * nvram erase is safe only if board_id, MACs and calibration can be rebuilt
 * afterwards: CFE re-seeds them from bd_orig (may hold Tomato64 by now) and
 * t64_migration_init() repairs them from the board_data copy. Without a valid
 * copy or an intact original, an erase would lose them for good.
 */
int t64_migration_erase_allowed(void)
{
	unsigned char *buf;
	int ok = 0;

	if ((board = find_board()) == NULL)
		return 1;

	if ((buf = malloc(board->bd_size)) == NULL)
		return 0;

	if ((bd_read("board_data", buf) == 0 && bd_valid(buf)) ||
	    (bd_read("board_data_orig", buf) == 0 && bd_valid(buf)))
		ok = 1;

	free(buf);

	return ok;
}

void t64_migration_init(void)
{
	unsigned char *orig = NULL, *copy = NULL, *src = NULL;
	const unsigned char *m;
	char id[BD_ID_LEN + 1], mac[18];
	int copy_ok, orig_ok, id_ok, i;
	int dirty = 0;

	if ((board = find_board()) == NULL)
		return;

	t64log("%s board, factory board_data at 0x%x (0x%x bytes)", board->name, board->bd_orig, board->bd_size);

	orig = malloc(board->bd_size);
	copy = malloc(board->bd_size);
	if (!orig || !copy)
		goto out;

	/*
	 * 1. Keep the factory location (bd_orig) and the copy (0x7E00000) in
	 *    sync. Never overwrite a valid block; if both are valid but differ,
	 *    leave both alone.
	 */
	copy_ok = (bd_read("board_data", copy) == 0) && bd_valid(copy);
	orig_ok = !board->in_place && (bd_read("board_data_orig", orig) == 0) && bd_valid(orig);

	if (board->in_place) {
		/* "board_data" is the factory block itself: nothing to copy or restore */
		if (!copy_ok)
			t64log("no valid board_data found - keep your backup safe");
	}
	else if (!copy_ok && orig_ok) {
		/* stock FreshTomato -> migration build: preserve before Tomato64 overwrites it */
		if (bd_write("board_data", orig) == 0) {
			t64log("board_data backed up: 0x%x -> 0x7E00000", board->bd_orig);
			memcpy(copy, orig, board->bd_size);
			copy_ok = 1;
		}
		else
			t64log("board_data backup FAILED: 0x%x -> 0x7E00000", board->bd_orig);
	}
	else if (copy_ok && !orig_ok) {
		/* Tomato64 -> migration build: put it back where CFE and stock FreshTomato read it */
		if (fw_ends_below_board_data()) {
			if (bd_write("board_data_orig", copy) == 0) {
				t64log("board_data restored: 0x7E00000 -> 0x%x", board->bd_orig);
				memcpy(orig, copy, board->bd_size);
				orig_ok = 1;
			}
			else
				t64log("board_data restore FAILED: 0x7E00000 -> 0x%x", board->bd_orig);
		}
	}
	else if (copy_ok && orig_ok) {
		if (memcmp(copy, orig, board->bd_size) != 0)
			t64log("board_data at 0x%x and 0x7E00000 differ - leaving both unchanged", board->bd_orig);
	}
	else
		t64log("no valid board_data found - keep your backup safe");

	t64log("board_data at 0x%x: %s", board->bd_orig, (board->in_place ? copy_ok : orig_ok) ? "OK" : "NOT VALID");
	if (!board->in_place)
		t64log("board_data copy at 0x7E00000: %s", copy_ok ? "OK" : "NOT VALID");

	src = copy_ok ? copy : (orig_ok ? orig : NULL);

	/* 2. Board ID: CFE seeds it from bd_orig, which may now hold Tomato64 */
	if (src) {
		memcpy(id, src, BD_ID_LEN);
		id[BD_ID_LEN] = '\0';
	}
	else if (!board->in_place)
		strlcpy(id, board->ids[0], sizeof(id));
	else
		id[0] = '\0';	/* the ID tells different models apart here: do not guess */

	id_ok = 0;
	for (i = 0; board->ids[i]; i++) {
		if (nvram_match("board_id", (char *)board->ids[i]))
			id_ok = 1;
	}
	if (!id_ok && id[0])
		dirty |= set_if_changed("board_id", id);

	/* 3. LAN MAC, from board_data offset 0x40 */
	if (src && bad_mac(nvram_get(board->et_macs[0]))) {
		m = src + BD_MAC0_OFF;
		snprintf(mac, sizeof(mac), "%02x:%02x:%02x:%02x:%02x:%02x", m[0], m[1], m[2], m[3], m[4], m[5]);
		if (!bad_mac(mac)) {
			for (i = 0; board->et_macs[i]; i++)
				dirty |= set_if_changed(board->et_macs[i], mac);
			/* derived per-radio MACs are rebuilt by the model defaults below */
			for (i = 0; board->radio_macs[i]; i++)
				nvram_unset(board->radio_macs[i]);
			/* re-running the model defaults resets rpcal to generic values,
			 * so the per-unit ones must be re-read from board_data too */
			nvram_unset("t_fix1");
			nvram_unset("caldata_ready");
		}
	}

	/*
	 * 4. Radio SROM set: if it is gone, make init_nvram() re-apply the model's
	 *    per-radio defaults and the per-unit rpcal values (setcaldata()
	 *    reads mtd "board_data", i.e. the copy).
	 */
	for (i = 0; board->srom_check[i]; i++) {
		if (!nvram_get(board->srom_check[i])) {
			t64log("radio SROM data missing (%s), re-applying defaults", board->srom_check[i]);
			nvram_unset("t_fix1");
			nvram_unset("caldata_ready");
			dirty = 1;
			break;
		}
	}

	/* 5. Let CFE recovery (nmrpflash/TFTP) accept FreshTomato after Tomato64 */
	if (!board->in_place)
		dirty |= set_if_changed("bypass_board_id", "1");

	if (dirty)
		nvram_commit();

out:
	free(orig);
	free(copy);
}

/* One line of the Upgrade page's checklist; text must not need JS escaping */
static int status_check(int *all_ok, int ok, const char *fmt, ...)
{
	char msg[160];
	va_list ap;

	va_start(ap, fmt);
	vsnprintf(msg, sizeof(msg), fmt, ap);
	va_end(ap);

	printf("t64.checks.push([%d,'%s']);\n", ok ? 1 : 0, msg);
	if (!ok)
		*all_ok = 0;

	return ok;
}

static unsigned int mtd_size(const char *name)
{
	char dev[32];
	mtd_info_t mi;
	int mtd, fd, ret;

	if ((mtd = getMTD(name)) < 0)
		return 0;

	snprintf(dev, sizeof(dev), "/dev/mtd%dro", mtd);
	if ((fd = open(dev, O_RDONLY)) < 0)
		return 0;
	ret = ioctl(fd, MEMGETINFO, &mi);
	close(fd);

	return (ret == 0) ? mi.size : 0;
}

/*
 * t64-status            is it safe to install Tomato64? (JavaScript for admin-upgrade.asp)
 * t64-status board_data write the unit's board_data to stdout, for the backup download
 *
 * Checks flash and nvram as they are now, and changes neither.
 */
int t64_status_main(int argc, char *argv[])
{
	unsigned char *orig = NULL, *copy = NULL, *src;
	const char *id;
	unsigned int linux_size;
	int copy_ok, orig_ok, ok, i;
	int all_ok = 1;
	int ret = 1;
	int dump = (argc > 1) && (strcmp(argv[1], "board_data") == 0);

	board = find_board();

	if (!dump)
		printf("\nt64 = { model: '%s', ok: 0, bd: 0, checks: [] };\n", board ? board->name : "");

	if (!board) {
		if (!dump)
			status_check(&all_ok, 0, "This router is not supported by the Tomato64 migration build");
		return 1;
	}

	orig = malloc(board->bd_size);
	copy = malloc(board->bd_size);
	if (!orig || !copy)
		goto out;

	/* "board_data" is the factory block itself on in_place boards, else the copy */
	copy_ok = (bd_read("board_data", copy) == 0) && bd_valid(copy);
	orig_ok = !board->in_place && (bd_read("board_data_orig", orig) == 0) && bd_valid(orig);
	src = copy_ok ? copy : (orig_ok ? orig : NULL);

	if (dump) {
		if (src && (fwrite(src, 1, board->bd_size, stdout) == board->bd_size) && (fflush(stdout) == 0))
			ret = 0;
		goto out;
	}

	/* the expanded "linux" partition must end where board_data starts */
	linux_size = (board->in_place ? board->bd_orig : BD_COPY_OFF) - LINUX_START;
	status_check(&all_ok, (mtd_size("linux") == linux_size) && (mtd_size("board_data") == board->bd_size),
	             "Flash layout: %u MB available for Tomato64", linux_size >> 20);

	if (board->in_place)
		status_check(&all_ok, copy_ok, "Factory board_data at 0x%x is valid (Tomato64 does not overwrite it)", board->bd_orig);
	else {
		status_check(&all_ok, orig_ok, "Factory board_data at 0x%x is valid", board->bd_orig);
		status_check(&all_ok, copy_ok, "Copy of board_data at 0x%x is valid", BD_COPY_OFF);
		if (copy_ok && orig_ok)
			status_check(&all_ok, memcmp(copy, orig, board->bd_size) == 0, "The copy is identical to the factory board_data");
	}

	/* same rule as t64_migration_init(): a known ID, or the one in board_data */
	id = nvram_safe_get("board_id");
	ok = src && *id && (strlen(id) < BD_ID_LEN) && (strncmp(id, (const char *)src, BD_ID_LEN) == 0);
	for (i = 0; board->ids[i]; i++) {
		if (strcmp(id, board->ids[i]) == 0)
			ok = 1;
	}
	status_check(&all_ok, ok, "Board ID in NVRAM");

	for (i = 0, ok = 1; board->et_macs[i]; i++) {
		if (bad_mac(nvram_get(board->et_macs[i])))
			ok = 0;
	}
	status_check(&all_ok, ok, "LAN MAC address in NVRAM");

	for (i = 0, ok = nvram_match("caldata_ready", "1"); board->srom_check[i]; i++) {
		if (!nvram_get(board->srom_check[i]))
			ok = 0;
	}
	status_check(&all_ok, ok, "Wi-Fi radio data in NVRAM");

	if (!board->in_place)
		status_check(&all_ok, nvram_match("bypass_board_id", "1"), "Bootloader recovery accepts FreshTomato after Tomato64");

	printf("t64.bd = %d;\nt64.ok = %d;\n", src ? 1 : 0, all_ok);
	ret = !all_ok;

out:
	free(orig);
	free(copy);

	return ret;
}
