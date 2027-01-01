
.PHONY: dietall
dietall:
	mkdir -p release/diet_images
	@for t in ac68diet n18diet ac15diet ac18diet f9kdiet dir868ldiet r7000diet ex7000diet r6200v2diet r6300diet r6400diet xr300diet ws880diet wzr1750diet ea6700diet ea6350v1diet ea6350v2diet r1ddiet; do \
		echo "=== Building SDK6 $$t ==="; \
		rm -f release/src-rt-6.x.4708/tomato_profile.mak release/src-rt-6.x.4708/image/*.trx release/src-rt-6.x.4708/image/*.chk; \
		$(MAKE) -C release/src-rt-6.x.4708 $$t && cp -fv release/src-rt-6.x.4708/image/*.trx release/diet_images/; \
	done
	@for t in r8000diet ac3200diet; do \
		echo "=== Building SDK7 $$t ==="; \
		rm -f release/src-rt-7.x.main/src/tomato_profile.mak release/src-rt-7.x.main/src/image/*.trx release/src-rt-7.x.main/src/image/*.chk; \
		$(MAKE) -C release/src-rt-7.x.main/src $$t && cp -fv release/src-rt-7.x.main/src/image/*.trx release/diet_images/; \
	done
	@for t in ac5300-128diet ac3100-128diet ac88u-128diet; do \
		echo "=== Building SDK7.14 $$t ==="; \
		rm -f release/src-rt-7.14.114.x/src/tomato_profile.mak release/src-rt-7.14.114.x/src/image/*.trx release/src-rt-7.14.114.x/src/image/*.chk; \
		$(MAKE) -C release/src-rt-7.14.114.x/src $$t && cp -fv release/src-rt-7.14.114.x/src/image/*.trx release/diet_images/; \
	done
