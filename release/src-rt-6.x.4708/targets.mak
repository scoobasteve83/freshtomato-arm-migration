ac68e:
	@$(MAKE) e NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="ASUS" TUXERA=y TUXERA_HFS=y LINUX_MTD=48 BRCM_NAND_JFFS2=y DPSTA=y BSD=y IRQBALANCE=y

ac68z:
	@$(MAKE) z NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="ASUS" TUXERA=y TUXERA_HFS=y LINUX_MTD=48 BRCM_NAND_JFFS2=y DPSTA=y BSD=y IRQBALANCE=y

n18e:
	@$(MAKE) e NVRAM_64K=y NAND=y ARMCPUSMP="up" ASUS_TRX="ASUS" UFSD="ASUS" LINUX_MTD=48 BRCM_NAND_JFFS2=y DPSTA=n BSD=n

n18z:
	@$(MAKE) z NVRAM_64K=y NAND=y ARMCPUSMP="up" ASUS_TRX="ASUS" UFSD="ASUS" LINUX_MTD=48 BRCM_NAND_JFFS2=y DPSTA=n BSD=n

ac15e:
	@$(MAKE) e NVRAM_64K=y SPI=y BCMSMP=y ASUS_TRX="AC15" TUXERA=y TUXERA_HFS=y DPSTA=y BSD=y IRQBALANCE=y NO_TRXKEY=y

ac18e:
	@$(MAKE) e NVRAM_64K=y SPI=y NAND=y BCMSMP=y ASUS_TRX="AC18" TUXERA=y TUXERA_HFS=y DPSTA=y BSD=y IRQBALANCE=y NO_TRXKEY=y

ac18y:
	@$(MAKE) y NVRAM_64K=y SPI=y NAND=y BCMSMP=y ASUS_TRX="AC18" TUXERA=y TUXERA_HFS=y DPSTA=y BSD=y IRQBALANCE=y NO_TRXKEY=y

f9ke:
	@$(MAKE) e NVRAM_64K=y SPI=y ASUS_TRX="BELKIN" ARMCPUSMP="up" TUXERA=y TUXERA_HFS=y DPSTA=n BSD=y

dir868l:
	@$(MAKE) bin NVRAM_SIZE=32 NAND=y BCMSMP=y ASUS_TRX="DLINK" CTF=y GRO=y NTFS=y HFS=y BBEXTRAS=y USBEXTRAS=y EBTABLES=y IPV6SUPP=y MEDIASRV=y B=E BUILD_DESC="Custom" USB="USB" \
	    DNSSEC=y DNSCRYPT=y STUBBY=y HAVEGED=y UPS=y NANO=y OPENSSL30=y DPSTA=y BSD=n IRQBALANCE=y PROXY=y

dir868lwg:
	@$(MAKE) bin NVRAM_SIZE=32 NAND=y BCMSMP=y ASUS_TRX="DLINK" CTF=y GRO=y NTFS=y HFS=y BBEXTRAS=y USBEXTRAS=y EBTABLES=y IPV6SUPP=y MEDIASRV=y B=E BUILD_DESC="Custom_WG" USB="USB" \
	    DNSSEC=y DNSCRYPT=y STUBBY=y HAVEGED=y UPS=y NANO=y OPENSSL30=y DPSTA=y BSD=n IRQBALANCE=y PROXY=y WIREGUARD=y

r7000e:
	@$(MAKE) e NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR" UFSD="ASUS" DPSTA=y BSD=y IRQBALANCE=y

r7000z:
	@$(MAKE) z NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR" UFSD="ASUS" DPSTA=y BSD=y IRQBALANCE=y

# Tomato64 migration build (R7000). Two separate builds - run each in a clean tree:
#  r7000t64:    .trx to install from FreshTomato or Tomato64 (VPN profile, as r7000e)
#  r7000t64rec: .chk for nmrpflash recovery of a router that has Tomato64 installed
#               (small "initial" profile, as r7000init - CFE's NMRP cannot take an
#               AIO-sized image). CFE compares the .chk board ID with the first bytes
#               at 0x2200000, which on a Tomato64 router is a UBI erase-block header
#               ("UBI#\x01\0\0\0"), so the recovery .chk carries that as its board ID.
r7000t64:
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR" B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" V2="T64migration"

r7000t64rec:
	@printf 'UBI#\001' > wnrtool/compatible_r7000_t64.txt
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" V2="T64migration" \
	    NETGEAR_CHK="R7000-T64recovery" BOARDID_FILE="compatible_r7000_t64.txt" FW_CFG_FILE="tomato_cfg.h"

ex7000e:
	@$(MAKE) e NVRAM_64K=y SPI=y BCMSMP=y ASUS_TRX="NETGEAR_EX" UFSD="ASUS" DPSTA=y BSD=y IRQBALANCE=y

ex6200mi:
	@$(MAKE) bin NVRAM_64K=y SPI=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y CTF=y BSD=y OPENSSL30=y KERN_SIZE_OPT=y DO_OPTIMIZE_SIZE=y NO_CIFS=y NO_JFFS=y NO_BONDING=y NO_SAMBA=y ASUS_TRX="NETGEAR_EX62" BUILD_DESC="mini"

r6200v2e:
	@$(MAKE) e NVRAM_64K=y NAND=y ARMCPUSMP="up" ASUS_TRX="NETGEAR2" UFSD="ASUS" DPSTA=n BSD=y

r6200v2z:
	@$(MAKE) z NVRAM_64K=y NAND=y ARMCPUSMP="up" ASUS_TRX="NETGEAR2" UFSD="ASUS" DPSTA=n BSD=y

r6300e:
	@$(MAKE) e NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR_LIGHT" UFSD="ASUS" DPSTA=y BSD=y IRQBALANCE=y

r6300y:
	@$(MAKE) y NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR_LIGHT" UFSD="ASUS" DPSTA=y BSD=y IRQBALANCE=y

r6400e:
	@$(MAKE) e NVRAM_128K=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR" UFSD="ASUS" DPSTA=y BSD=y IRQBALANCE=y

r6400z:
	@$(MAKE) z NVRAM_128K=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR" UFSD="ASUS" DPSTA=y BSD=y IRQBALANCE=y

xr300e:
	@$(MAKE) e NVRAM_128K=y DRAM_512M=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR" UFSD="ASUS" DPSTA=y BSD=y IRQBALANCE=y

xr300z:
	@$(MAKE) z NVRAM_128K=y DRAM_512M=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR" UFSD="ASUS" DPSTA=y BSD=y IRQBALANCE=y

ac1450init:
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="AC1450" BOARDID_FILE="compatible_ac1450.txt" FW_CFG_FILE="tomato_cfg.h"

r7000init:
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="R7000" BOARDID_FILE="compatible_r7000.txt" FW_CFG_FILE="tomato_cfg.h"
	
ex7000init:
	@$(MAKE) bin NVRAM_64K=y SPI=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="EX7000" BOARDID_FILE="compatible_ex7000.txt" FW_CFG_FILE="tomato_cfg.h"

ex6200init:
	@$(MAKE) bin NVRAM_64K=y SPI=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y KERN_SIZE_OPT=y DO_OPTIMIZE_SIZE=y NO_CIFS=y NO_JFFS=y NO_BONDING=y NO_SAMBA=y BUILD_DESC="initial" NETGEAR_CHK="EX6200" BOARDID_FILE="compatible_ex6200.txt" FW_CFG_FILE="tomato_cfg.h"

r6900init:
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="R6900" BOARDID_FILE="compatible_r6900.txt" FW_CFG_FILE="tomato_cfg.h"

r6200v2init:
	@$(MAKE) bin NVRAM_64K=y NAND=y ARMCPUSMP="up" B=E IPV6SUPP=y DPSTA=n BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="R6200v2" BOARDID_FILE="compatible_r6200v2.txt" FW_CFG_FILE="tomato_cfg.h"

r6250init:
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="R6250" BOARDID_FILE="compatible_r6250.txt" FW_CFG_FILE="tomato_cfg.h"

r6300v2init:
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="R6300v2" BOARDID_FILE="compatible_r6300v2.txt" FW_CFG_FILE="tomato_cfg.h"

r6300v2init_ch:
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="R6300v2_ch" BOARDID_FILE="compatible_r6300v2_ch.txt" FW_CFG_FILE="tomato_cfg.h"

r6400init:
	@$(MAKE) bin NVRAM_128K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="R6400" BOARDID_FILE="compatible_r6400.txt" FW_CFG_FILE="tomato_cfg.h"

r6400v2init:
	@$(MAKE) bin NVRAM_128K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="R6400v2" BOARDID_FILE="compatible_r6400v2.txt" FW_CFG_FILE="tomato_cfg.h"

r6700v1init:
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="R6700v1" BOARDID_FILE="compatible_r6700v1.txt" FW_CFG_FILE="tomato_cfg.h"

r6700v3init:
	@$(MAKE) bin NVRAM_128K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="R6700v3" BOARDID_FILE="compatible_r6700v3.txt" FW_CFG_FILE="tomato_cfg.h"

xr300init:
	@$(MAKE) bin NVRAM_128K=y DRAM_512M=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" NETGEAR_CHK="XR300" BOARDID_FILE="compatible_xr300.txt" FW_CFG_FILE="tomato_cfg.h"

ws880e:
	@$(MAKE) e NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="HUAWEI" DPSTA=y BSD=y IRQBALANCE=y

ws880z:
	@$(MAKE) z NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="HUAWEI" DPSTA=y BSD=y IRQBALANCE=y

wzr1750:
	@$(MAKE) bin NVRAM_SIZE=32 SPI=y DRAM_512M=y NAND=y BCMSMP=y ASUS_TRX="BUFFALO" LINUX_MTD=119 CTF=y GRO=y NTFS=y HFS=y BBEXTRAS=y USBEXTRAS=y EBTABLES=y IPV6SUPP=y MEDIASRV=y B=E BUILD_DESC="Custom" USB="USB" \
	    DNSSEC=y DNSCRYPT=y STUBBY=y HAVEGED=y UPS=y NANO=y OPENSSL30=y DPSTA=y BSD=n IRQBALANCE=y PROXY=y

wzr1750wg:
	@$(MAKE) bin NVRAM_SIZE=32 SPI=y DRAM_512M=y NAND=y BCMSMP=y ASUS_TRX="BUFFALO" LINUX_MTD=119 CTF=y GRO=y NTFS=y HFS=y BBEXTRAS=y USBEXTRAS=y EBTABLES=y IPV6SUPP=y MEDIASRV=y B=E BUILD_DESC="Custom_WG" USB="USB" \
	    DNSSEC=y DNSCRYPT=y STUBBY=y HAVEGED=y UPS=y NANO=y OPENSSL30=y DPSTA=y BSD=n IRQBALANCE=y PROXY=y WIREGUARD=y

r6400t64:
	@$(MAKE) bin NVRAM_128K=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR" B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" V2="T64migration"

xr300t64:
	@$(MAKE) bin NVRAM_128K=y DRAM_512M=y NAND=y BCMSMP=y ASUS_TRX="NETGEAR" B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" V2="T64migration"

r6400t64rec:
	@printf "UBI#\001" > wnrtool/compatible_r6400_t64.txt
	@$(MAKE) bin NVRAM_128K=y NAND=y BCMSMP=y B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" V2="T64migration" NETGEAR_CHK="R6400-T64recovery" BOARDID_FILE="compatible_r6400_t64.txt" FW_CFG_FILE="tomato_cfg.h"

ea6700t64:
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="LINKSYS" FAILSAFE_UPGRADE=n B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" V2="T64migration"

ea6700e:
	@$(MAKE) e NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="LINKSYS" FAILSAFE_UPGRADE=n DPSTA=y BSD=y IRQBALANCE=y

ea6700z:
	@$(MAKE) z NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="LINKSYS" FAILSAFE_UPGRADE=n DPSTA=y BSD=y IRQBALANCE=y

ea6350v1e:
	@$(MAKE) e NVRAM_64K=y NAND=y ARMCPUSMP="up" ASUS_TRX="LINKSYS2" FAILSAFE_UPGRADE=n DPSTA=n BSD=y

ea6350v1z:
	@$(MAKE) z NVRAM_64K=y NAND=y ARMCPUSMP="up" ASUS_TRX="LINKSYS2" FAILSAFE_UPGRADE=n DPSTA=n BSD=y

ea6350v2e:
	@$(MAKE) e NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="LINKSYS3" FAILSAFE_UPGRADE=n DPSTA=y BSD=y IRQBALANCE=y

ea6350v2y:
	@$(MAKE) y NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="LINKSYS3" FAILSAFE_UPGRADE=n DPSTA=y BSD=y IRQBALANCE=y

r1do:
	@$(MAKE) o NVRAM_64K=y BCMSMP=y XIAOMI_TRX="R1D" SATA=y NO_JFFS=y FANCTRL=y DPSTA=y TUXERA=y TUXERA_HFS=y BSD=y

# Tomato64 <8MB ("initial" profile) migration & recovery builds for all supported
# 128MB NAND models (excludes 16MB SPI targets):
#  - Single target (run in a clean tree):
#      make clean && make r7000t64        (R7000, R6900, R6700v1)
#      make clean && make r7000t64rec     (R7000/R6900/R6700v1 nmrpflash .chk)
#      make clean && make r6400t64        (R6400, R6400v2, R6700v3 128K)
#      make clean && make xr300t64        (XR300, R6700v3 512M)
#      make clean && make r6400t64rec     (R6400/R6400v2/R6700v3/XR300 nmrpflash .chk)
#      make clean && make ea6700t64       (Linksys EA6400, EA6500v2, EA6700, EA6900)
#      make -C ../src-rt-7.x.main/src clean && make -C ../src-rt-7.x.main/src r8000t64
#      make -C ../src-rt-7.x.main/src clean && make -C ../src-rt-7.x.main/src r8000t64rec
#  - Parallelism: FreshTomato enables PARALLEL_BUILD=-j$(nproc) automatically;
#    pass PARALLEL_BUILD=-j4 (or -j1) to override core count.
#  - All <8MB targets at once (collects all images into image/t64mig8mall/):
asust64:
	@$(MAKE) bin NVRAM_64K=y NAND=y BCMSMP=y ASUS_TRX="ASUS" B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" V2="T64migration"

buffalot64:
	@$(MAKE) bin NVRAM_SIZE=32 SPI=y DRAM_512M=y NAND=y BCMSMP=y ASUS_TRX="BUFFALO" B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" V2="T64migration"

dlinkt64:
	@$(MAKE) bin NVRAM_SIZE=32 NAND=y BCMSMP=y ASUS_TRX="DLINK" B=E IPV6SUPP=y DPSTA=y BSD=y OPENSSL30=y BUILD_DESC="initial" V2="T64migration"

t64mig8mall:
	@mkdir -p image/t64mig8mall
	@$(MAKE) clean && $(MAKE) r7000t64 && cp -f image/freshtomato-R7000-* image/freshtomato-R6900-* image/freshtomato-R6700v1-* image/t64mig8mall/
	@$(MAKE) clean && $(MAKE) r7000t64rec && cp -f image/freshtomato-R7000-T64recovery-* image/t64mig8mall/
	@$(MAKE) clean && $(MAKE) r6400t64 && cp -f image/freshtomato-R6400-* image/freshtomato-R6400v2-* image/freshtomato-R6700v3-* image/t64mig8mall/
	@$(MAKE) clean && $(MAKE) xr300t64 && cp -f image/freshtomato-XR300-* image/freshtomato-R6700v3-*-512M* image/t64mig8mall/
	@$(MAKE) clean && $(MAKE) r6400t64rec && cp -f image/freshtomato-R6400-T64recovery-* image/t64mig8mall/
	@$(MAKE) clean && $(MAKE) ea6700t64 && cp -f image/freshtomato-EA6400-* image/freshtomato-EA6500v2-* image/freshtomato-EA6700-* image/freshtomato-EA6900-* image/t64mig8mall/
	@$(MAKE) -C ../src-rt-7.x.main/src clean && $(MAKE) -C ../src-rt-7.x.main/src r8000t64 && cp -f ../src-rt-7.x.main/src/image/freshtomato-R8000-* ../src-rt-7.x.main/src/image/freshtomato-R7900-* image/t64mig8mall/
	@$(MAKE) -C ../src-rt-7.x.main/src clean && $(MAKE) -C ../src-rt-7.x.main/src r8000t64rec && cp -f ../src-rt-7.x.main/src/image/freshtomato-R8000-T64recovery-* image/t64mig8mall/
	@$(MAKE) clean && $(MAKE) asust64 && cp -f image/freshtomato-K26ARM-*-T64migration-initial-*.trx image/t64mig8mall/
	@$(MAKE) clean && $(MAKE) buffalot64 && cp -f image/freshtomato-WZR-1750DHP-* image/freshtomato-WXR-1900DHP-* image/t64mig8mall/
	@$(MAKE) clean && $(MAKE) dlinkt64 && cp -f image/freshtomato-DIR-885L-* image/freshtomato-DIR-890L-* image/t64mig8mall/
	@$(MAKE) -C ../src-rt-7.x.main/src clean && $(MAKE) -C ../src-rt-7.x.main/src ac3200t64 && cp -f ../src-rt-7.x.main/src/image/freshtomato-RT-AC3200-* image/t64mig8mall/
	@$(MAKE) -C ../src-rt-7.14.114.x/src clean && $(MAKE) -C ../src-rt-7.14.114.x/src ac88ut64 && cp -f ../src-rt-7.14.114.x/src/image/freshtomato-RT-AC88U-* ../src-rt-7.14.114.x/src/image/freshtomato-RT-AC3100-* ../src-rt-7.14.114.x/src/image/freshtomato-RT-AC5300-* image/t64mig8mall/
	@cp -f wnrtool/rebuild_board_data.py image/t64mig8mall/
