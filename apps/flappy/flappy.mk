# --- Flappy: a Flappy Bird style game for the C64 (PAL) -------------------------
#   make flappy         build/flappy.prg
#   make flappy-run     open it in VICE
#
# Commodore 64 only: sprites, raster IRQ, joystick and keyboard matrix.

build/flappy.prg: apps/flappy/flappy.s
	@mkdir -p build
	ca65 -t c64 -l build/flappy.lst -o build/flappy.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -m build/flappy.map -o $@ build/flappy.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

flappy: build/flappy.prg

flappy-run: build/flappy.prg
	$(call vice,$<)

.PHONY: flappy flappy-run
