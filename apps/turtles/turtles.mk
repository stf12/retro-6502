# --- Defend the Turtles: a game for the C64 (PAL) --------------------------------
#   make turtles            build/turtles.prg
#   make turtles-run        open it in VICE
#   make turtles-gfx        redraw apps/turtles/gfx.s from the art in tools/turtles_gfx.py
#   make turtles-profile    where the CPU time goes (py65, about 15 seconds)
#
# Commodore 64 only: sprites, raster IRQ, multicolour characters, joystick and
# keyboard matrix.

TURTLES_SRC = apps/turtles/turtles.s apps/turtles/gfx.s

build/turtles.prg: $(TURTLES_SRC)
	@mkdir -p build
	ca65 -t c64 -g -I apps/turtles -l build/turtles.lst -o build/turtles.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -m build/turtles.map --dbgfile build/turtles.dbg \
		-Ln build/turtles.lbl -o $@ build/turtles.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

turtles: build/turtles.prg

turtles-run: build/turtles.prg
	$(call vice,$<)

# The characters and Kim's sprites are drawn as text in tools/turtles_gfx.py.
# Only the Python standard library is needed.
turtles-gfx:
	python3 tools/turtles_gfx.py -o apps/turtles/gfx.s

# Measure the CPU time per frame and per routine over 5 nights played by an
# autopilot; the summary and the figure go to docs/images.
turtles-profile: build/turtles.prg $(PY)
	$(PY) tools/turtles_profile.py build/turtles.prg build/turtles.lbl --nights 5 \
		--json docs/images/turtles-profile.json --svg docs/images/turtles-profile.svg

.PHONY: turtles turtles-run turtles-gfx turtles-profile
