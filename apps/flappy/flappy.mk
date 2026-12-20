# --- Flappy: a Flappy Bird style game for the C64 (PAL) -------------------------
#   make flappy             build/flappy.prg
#   make flappy-run         open it in VICE
#   make flappy-demo        build/flappy-demo.prg: plays by itself (AUTOPLAY)
#   make flappy-demo-run    open the demo in VICE
#   make flappy-figures     redraw the SVG figures of docs/flappy.md
#   make flappy-sid         build/flappy.sid: the music for any SID player
#   make flappy-profile     where the CPU time goes (py65, about 20 seconds)
#   make flappy-memory      how much memory it takes, part by part
#
# Commodore 64 only: sprites, raster IRQ, scrolling, joystick and keyboard matrix.

FLAPPY_SRC = apps/flappy/flappy.s apps/flappy/sound.s lib/sidplay.s apps/flappy/songs.s apps/flappy/scenery.s apps/flappy/logo.s

build/flappy.prg: $(FLAPPY_SRC)
	@mkdir -p build
	ca65 -t c64 -g -I lib -I apps/flappy -l build/flappy.lst -o build/flappy.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -m build/flappy.map --dbgfile build/flappy.dbg \
		-o $@ build/flappy.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

build/flappy-demo.prg: $(FLAPPY_SRC)
	@mkdir -p build
	ca65 -t c64 -I lib -I apps/flappy -D AUTOPLAY -o build/flappy-demo.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -o $@ build/flappy-demo.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

build/flappy.sid: apps/flappy/flappy-sid.s apps/flappy/flappy-sid.cfg apps/flappy/sound.s lib/sidplay.s apps/flappy/songs.s
	@mkdir -p build
	ca65 -I lib -I apps/flappy -o build/flappy-sid.o $<
	ld65 -C apps/flappy/flappy-sid.cfg -o $@ build/flappy-sid.o
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

# The demo with debug labels, for tools/flappy/flappy_profile.py
build/flappy-demo-g.prg: $(FLAPPY_SRC)
	@mkdir -p build
	ca65 -t c64 -g -I lib -I apps/flappy -D AUTOPLAY -o build/flappy-demo-g.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -Ln build/flappy-demo-g.lbl -o $@ build/flappy-demo-g.o c64.lib

flappy: build/flappy.prg
flappy-sid: build/flappy.sid
flappy-demo: build/flappy-demo.prg

flappy-run: build/flappy.prg
	$(call vice,$<)

flappy-demo-run: build/flappy-demo.prg
	$(call vice,$<)

.PHONY: flappy flappy-run flappy-demo flappy-demo-run flappy-sid

# The figures of docs/flappy.md (SVG), drawn from the data in flappy.s.
# Only the Python standard library is needed.
flappy-figures:
	python3 tools/flappy/flappy_figures.py

# Measure the CPU time per frame and per routine; the summary goes to
# docs/images/flappy-profile.json, which the performance figure reads.
flappy-profile: build/flappy-demo-g.prg $(PY)
	$(PY) tools/flappy/flappy_profile.py build/flappy-demo-g.prg build/flappy-demo-g.lbl \
		--json docs/images/flappy-profile.json

# Memory used, part by part, from the debug file of the build; the summary
# goes to docs/images/flappy-memory.json, which the memory figure reads.
flappy-memory: build/flappy.prg
	python3 tools/flappy/flappy_memory.py build/flappy.dbg --json docs/images/flappy-memory.json

.PHONY: flappy-figures flappy-profile flappy-memory
