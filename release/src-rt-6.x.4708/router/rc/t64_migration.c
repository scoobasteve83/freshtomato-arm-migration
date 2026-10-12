/*
 * Tomato64 migration build - Netgear R7000 (and R6900/R6700v1, same board).
 *
 * This FreshTomato build is the stepping stone to Tomato64. Its kernel grows
 * the "linux" partition to 124 MB (0x200000-0x7E00000), right over the
 * factory board_data block at 0x2200000 that CFE reads on every boot (board
 * ID, MACs, radio calibration). Once Tomato64 is written there, that block is
 * gone, so this module:
 *
 *  - copies the factory board_data (mtd "board_data_orig", 0x2200000) to
 *    mtd "board_data" (0x7E00000) while it is still intact. Tomato64's
 *    bcm47xxpart parser finds the copy by its MPFR magic and leaves it alone;
 *  - on the way back from Tomato64, writes the copy back to 0x2200000 so CFE
 *    and stock FreshTomato find the real board_data again;
 *  - repairs board_id, et0macaddr and the radio SROM/calibration set in
 *    nvram if they are missing or were seeded from a destroyed board_data
 *    (e.g. after a CFE nvram erase), using the copy as the source;
 *  - sets bypass_board_id=1 so CFE's NMRP/TFTP recovery accepts a normal
 *    FreshTomato .chk even though board_data no longer matches.
 *
 * Runs every boot from sysinit, before init_nvram(). Every step is a no-op
 * when there is nothing to do.
 */

#include "rc.h"

#include <stdarg.h>
#include <fcntl.h>
#include <sys/ioctl.h>
#include <mtd/mtd-user.h>

#define BD_SIZE		0x40000
#define BD_ID_LEN	64
#define BD_MAC0_OFF	0x40
#define BD_MPFR_OFF	0x100
#define R7000_BOARD_ID	"U12H270T00_NETGEAR"
#define T64_MIGRATION_LOG	"/tmp/t64-migration.log"
#define TRX_MAGIC_HDR0	0x30524448	/* "HDR0" */
#define FW_MAX_BELOW_BD	0x2000000	/* linux starts at 0x200000, board_data at 0x2200000 */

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

static int is_r7000_board(void)
{
	return (nvram_match("boardnum", "32") &&
	        nvram_match("boardtype", "0x0665") &&
	        nvram_match("boardrev", "0x1301"));
}

/* A real Netgear board_data block: "U12H270T.." board ID and the MPFR block */
static int bd_valid(const unsigned char *buf)
{
	return ((memcmp(buf, "U12H270T", 8) == 0) &&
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
	return mtd_read_at(name, 0, buf, BD_SIZE);
}

/*
 * Is it safe to write 0x2200000 (mtd "board_data_orig")? It lies inside the
 * expanded "linux" partition, so the running firmware must end before it:
 * its TRX length must be at most 0x2000000.
 *
 * Bad blocks: bcm_nflash maps each access by its absolute address, not by the
 * mtd device used. Writes and erases at 0x2200000 resolve to "linux" and skip
 * bad blocks counted from 0x200000; reads resolve to "board_data_orig" and
 * count from 0x2200000. With a bad block in between, bd_write() erases and
 * writes the two blocks after the real ones, which lie past the running
 * firmware (written with the same "linux" mapping), and its read-back verify
 * fails. So the restore fails safely instead of landing in the wrong place.
 */
static int fw_ends_below_board_data(void)
{
	uint32_t hdr[2];

	if (mtd_read_at("linux", 0, (unsigned char *)hdr, sizeof(hdr)) != 0)
		return 0;
	if ((hdr[0] != TRX_MAGIC_HDR0) || (hdr[1] == 0) || (hdr[1] > FW_MAX_BELOW_BD)) {
		t64log("running firmware TRX length 0x%x reaches 0x2200000 - not restoring", hdr[1]);
		return 0;
	}

	return 1;
}

/* Erase and write a board_data partition (two 128K blocks), then verify */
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

	if ((ioctl(fd, MEMGETINFO, &mi) != 0) || (mi.size < BD_SIZE) || (mi.erasesize == 0))
		goto out;

	/*
	 * Refuse to work around bad blocks: the copy must sit at a fixed place.
	 * The R7000's bcm_nflash driver has no block_isbad (the ioctl returns
	 * -EOPNOTSUPP) and skips bad blocks itself on erase, read and write, so
	 * a copy can only end up shifted by a block - still found by Tomato64's
	 * bcm47xxpart, which looks for the MPFR magic block by block. Only a
	 * positive answer means "bad".
	 */
	for (off = 0; off < BD_SIZE; off += mi.erasesize) {
		if (ioctl(fd, MEMGETBADBLOCK, &off) > 0) {
			t64log("bad block in %s at +0x%llx, not writing", name, (unsigned long long)off);
			goto out;
		}
	}

	for (ei.start = 0; ei.start < BD_SIZE; ei.start += mi.erasesize) {
		ei.length = mi.erasesize;
		if (ioctl(fd, MEMERASE, &ei) != 0)
			goto out;
	}

	if ((lseek(fd, 0, SEEK_SET) != 0) || (write(fd, buf, BD_SIZE) != BD_SIZE))
		goto out;

	if ((chk = malloc(BD_SIZE)) == NULL)
		goto out;
	if ((lseek(fd, 0, SEEK_SET) == 0) && (read(fd, chk, BD_SIZE) == BD_SIZE) && (memcmp(chk, buf, BD_SIZE) == 0))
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
 * afterwards: CFE re-seeds them from 0x2200000 (may hold Tomato64 by now) and
 * t64_migration_init() repairs them from the board_data copy. Without a valid
 * copy or an intact original, an erase would lose them for good.
 */
int t64_migration_erase_allowed(void)
{
	unsigned char *buf;
	int ok = 0;

	if (!is_r7000_board())
		return 1;

	if ((buf = malloc(BD_SIZE)) == NULL)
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
	int copy_ok, orig_ok;
	int dirty = 0;

	if (!is_r7000_board())
		return;

	orig = malloc(BD_SIZE);
	copy = malloc(BD_SIZE);
	if (!orig || !copy)
		goto out;

	/*
	 * 1. Keep the factory location (0x2200000) and the copy (0x7E00000) in
	 *    sync. Never overwrite a valid block; if both are valid but differ,
	 *    leave both alone.
	 */
	copy_ok = (bd_read("board_data", copy) == 0) && bd_valid(copy);
	orig_ok = (bd_read("board_data_orig", orig) == 0) && bd_valid(orig);

	if (!copy_ok && orig_ok) {
		/* stock FreshTomato -> migration build: preserve before Tomato64 overwrites it */
		if (bd_write("board_data", orig) == 0) {
			t64log("board_data backed up: 0x2200000 -> 0x7E00000");
			memcpy(copy, orig, BD_SIZE);
			copy_ok = 1;
		}
		else
			t64log("board_data backup FAILED: 0x2200000 -> 0x7E00000");
	}
	else if (copy_ok && !orig_ok) {
		/* Tomato64 -> migration build: put it back where CFE and stock FreshTomato read it */
		if (fw_ends_below_board_data()) {
			if (bd_write("board_data_orig", copy) == 0) {
				t64log("board_data restored: 0x7E00000 -> 0x2200000");
				memcpy(orig, copy, BD_SIZE);
				orig_ok = 1;
			}
			else
				t64log("board_data restore FAILED: 0x7E00000 -> 0x2200000");
		}
	}
	else if (copy_ok && orig_ok) {
		if (memcmp(copy, orig, BD_SIZE) != 0)
			t64log("board_data at 0x2200000 and 0x7E00000 differ - leaving both unchanged");
	}
	else
		t64log("no valid board_data found - keep your backup safe");

	t64log("board_data at 0x2200000: %s", orig_ok ? "OK" : "NOT VALID");
	t64log("board_data copy at 0x7E00000: %s", copy_ok ? "OK" : "NOT VALID");

	src = copy_ok ? copy : (orig_ok ? orig : NULL);

	/* 2. Board ID: CFE seeds it from 0x2200000, which may now hold Tomato64 */
	if (src) {
		memcpy(id, src, BD_ID_LEN);
		id[BD_ID_LEN] = '\0';
	}
	else
		strlcpy(id, R7000_BOARD_ID, sizeof(id));

	if (!nvram_match("board_id", "U12H270T00_NETGEAR") &&
	    !nvram_match("board_id", "U12H270T10_NETGEAR") &&
	    !nvram_match("board_id", "U12H270T11_NETGEAR"))
		dirty |= set_if_changed("board_id", id);

	/* 3. LAN MAC, from board_data offset 0x40 */
	if (src && bad_mac(nvram_get("et0macaddr"))) {
		m = src + BD_MAC0_OFF;
		snprintf(mac, sizeof(mac), "%02x:%02x:%02x:%02x:%02x:%02x", m[0], m[1], m[2], m[3], m[4], m[5]);
		if (!bad_mac(mac)) {
			dirty |= set_if_changed("et0macaddr", mac);
			/* derived per-radio MACs are rebuilt by the model defaults below */
			nvram_unset("pci/1/1/macaddr");
			nvram_unset("pci/2/1/macaddr");
			/* re-running the model defaults resets rpcal to generic values,
			 * so the per-unit ones must be re-read from board_data too */
			nvram_unset("t_fix1");
			nvram_unset("caldata_ready");
		}
	}

	/*
	 * 4. Radio SROM set: if it is gone, make init_nvram() re-apply the R7000
	 *    pci/1/1 + pci/2/1 defaults and the per-unit rpcal values (setcaldata()
	 *    reads mtd "board_data", i.e. the copy).
	 */
	if (!nvram_get("pci/1/1/sromrev") || !nvram_get("pci/2/1/sromrev")) {
		t64log("radio SROM data missing, re-applying defaults");
		nvram_unset("t_fix1");
		nvram_unset("caldata_ready");
		dirty = 1;
	}

	/* 5. Let CFE recovery (nmrpflash/TFTP) accept FreshTomato after Tomato64 */
	dirty |= set_if_changed("bypass_board_id", "1");

	if (dirty)
		nvram_commit();

out:
	free(orig);
	free(copy);
}
