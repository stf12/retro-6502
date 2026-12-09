# --- Flappy: a Flappy Bird style game for the C64 (PAL) -------------------------
#   make flappy             build/flappy.prg
#   make flappy-run         open it in VICE
#   make flappy-demo        build/flappy-demo.prg: plays by itself (AUTOPLAY)
#   make flappy-demo-run    open the demo in VICE
#   make flappy-figures     redraw the SVG figures of docs/flappy.md
#
# Commodore 64 only: sprites, raster IRQ, scrolling, joystick and keyboard matrix.

build/flappy.prg: apps/flappy/flappy.s
	@mkdir -p build
	ca65 -t c64 -l build/flappy.lst -o build/flappy.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -m build/flappy.map -o $@ build/flappy.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

build/flappy-demo.prg: apps/flappy/flappy.s
	@mkdir -p build
	ca65 -t c64 -D AUTOPLAY -o build/flappy-demo.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -o $@ build/flappy-demo.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

flappy: build/flappy.prg
flappy-demo: build/flappy-demo.prg

flappy-run: build/flappy.prg
	$(call vice,$<)

flappy-demo-run: build/flappy-demo.prg
	$(call vice,$<)

.PHONY: flappy flappy-run flappy-demo flappy-demo-run

# The figures of docs/flappy.md (SVG), drawn from the data in flappy.s.
# Only the Python standard library is needed.
flappy-figures:
	python3 tools/flappy_figures.py

.PHONY: flappy-figures
