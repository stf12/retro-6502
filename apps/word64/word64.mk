# --- Word64: a word processor for the C64 ------------------------------------------
#   make word64         build/word64.prg
#   make word64-run     open it in VICE
#
# Commodore 64 only: screen memory, KERNAL keyboard (GETIN), RAM under BASIC.

build/word64.prg: apps/word64/word64.s
	@mkdir -p build
	ca65 -t c64 -g -l build/word64.lst -o build/word64.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -m build/word64.map -Ln build/word64.lbl \
		-o $@ build/word64.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

word64: build/word64.prg

word64-run: build/word64.prg
	$(call vice,$<)

.PHONY: word64 word64-run
