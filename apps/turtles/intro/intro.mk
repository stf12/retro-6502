# --- Defender of the Turtles: the intro and the disk ------------------------------
#   make turtles-intro      build/turtles_intro.prg: the poster and the instructions
#   make turtles-poster     redraw apps/turtles/intro/art.s (and the poster's
#                           previews, docs/images/turtles-poster.png and
#                           turtles.png, for the README) from
#                           tools/turtles/turtles_poster.py
#   make turtles-d64        build/turtles.d64: the intro, then the game
#   make turtles-d64-run    open the disk in VICE: the intro starts, and loads
#                           the game
#
# The intro loads TURTLES from the drive it came from, so it runs from the
# disk, not alone.

INTRO_SRC = apps/turtles/intro/intro.s apps/turtles/intro/art.s apps/turtles/sound.s lib/sidplay.s \
	apps/turtles/songs.s
INTRO_CFG = apps/turtles/intro/intro.cfg

build/turtles_intro.prg: $(INTRO_SRC) $(INTRO_CFG)
	@mkdir -p build
	ca65 -t c64 -g -I lib -I apps/turtles -I apps/turtles/intro -l build/turtles_intro.lst \
		-o build/turtles_intro.o $<
	ld65 -C $(INTRO_CFG) -u __EXEHDR__ -m build/turtles_intro.map \
		-Ln build/turtles_intro.lbl -o $@ build/turtles_intro.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

turtles-intro: build/turtles_intro.prg

# The poster is drawn in Python, with shapes, then fitted to the VIC-II's
# multicolour bitmap. Only the Python standard library is needed.
turtles-poster:
	python3 tools/turtles/turtles_poster.py -o apps/turtles/intro/art.s \
		--png docs/images/turtles-poster.png --screen docs/images/turtles.png

# The disk: the intro first (LOAD"*",8,1 and VICE's autostart take it),
# then the game. tools/d64.py writes the image: no VICE tools needed.
build/turtles.d64: build/turtles_intro.prg build/turtles.prg tools/d64.py
	python3 tools/d64.py $@ --name "DEFENDER" --id "DT" \
		build/turtles_intro.prg=DEFENDER build/turtles.prg=TURTLES

turtles-d64: build/turtles.d64

turtles-d64-run: build/turtles.d64
	$(call vice,$<)

.PHONY: turtles-intro turtles-poster turtles-d64 turtles-d64-run
