# --- Defender of the Turtles: a game for the C64 (PAL) ----------------------------
#   make turtles            build/turtles.prg
#   make turtles-run        open it in VICE
#   make turtles-gfx        redraw apps/turtles/gfx.s from the art in tools/turtles/turtles_gfx.py
#   make turtles-profile    where the CPU time goes (py65, about 15 seconds)
#   make turtles-music      redraw apps/turtles/songs.s from tools/turtles/turtles_music.py,
#                           and WAV previews of the songs and effects in build/music
#   make turtles-figures    the figures of docs/turtles.md (docs/images/turtles-*.svg)
#   make turtles-balance    the bot plays 8 games of 5 nights: eggs saved and lost,
#                           night by night (docs/images/turtles-balance.svg)
#   make turtles-voice      redo apps/turtles/voice.s (Kim's yell) from
#                           apps/turtles/kim_voice.m4a (needs ffmpeg and numpy)
#
# Commodore 64 only: sprites, raster IRQ, multicolour characters, joystick and
# keyboard matrix.

TURTLES_SRC = apps/turtles/turtles.s apps/turtles/gfx.s apps/turtles/sound.s lib/sidplay.s apps/turtles/songs.s \
	apps/turtles/voice.s
TURTLES_CFG = apps/turtles/turtles.cfg

build/turtles.prg: $(TURTLES_SRC) $(TURTLES_CFG)
	@mkdir -p build
	ca65 -t c64 -g -I lib -I apps/turtles -l build/turtles.lst -o build/turtles.o $<
	ld65 -C $(TURTLES_CFG) -u __EXEHDR__ -m build/turtles.map --dbgfile build/turtles.dbg \
		-Ln build/turtles.lbl -o $@ build/turtles.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

turtles: build/turtles.prg

turtles-run: build/turtles.prg
	$(call vice,$<)

# The characters and Kim's sprites are drawn as text in tools/turtles/turtles_gfx.py.
# Only the Python standard library is needed.
turtles-gfx:
	python3 tools/turtles/turtles_gfx.py -o apps/turtles/gfx.s

# Measure the CPU time per frame and per routine over 5 nights played by an
# autopilot; the summary and the figure go to docs/images.
turtles-profile: build/turtles.prg $(PY)
	$(PY) tools/turtles/turtles_profile.py build/turtles.prg build/turtles.lbl --nights 5 \
		--json docs/images/turtles-profile.json --svg docs/images/turtles-profile.svg

# The music and the effects are written as text in tools/turtles/turtles_music.py;
# the previews are an approximation of the SID, to listen before VICE.
turtles-music:
	python3 tools/turtles/turtles_music.py -o apps/turtles/songs.s --wav build/music

# Kim's yell: the recording cut, filtered and turned into 4-bit samples for
# the SID's volume register; build/voice.wav is how the C64 should sound.
turtles-voice: $(PY)
	@mkdir -p build
	$(PY) tools/turtles/turtles_voice.py apps/turtles/kim_voice.m4a -o apps/turtles/voice.s \
		--wav build/voice.wav --svg docs/images/turtles-voice.svg

# The bot plays: how many eggs are saved, night by night, and who takes
# the others (a few minutes).
turtles-balance: build/turtles.prg $(PY)
	$(PY) tools/turtles/turtles_balance.py build/turtles.prg build/turtles.lbl --games 8 \
		--nights 5 --json docs/images/turtles-balance.json \
		--svg docs/images/turtles-balance.svg

# The figures of docs/turtles.md, from the art and the numbers of the game.
# Only the Python standard library is needed.
turtles-figures: build/turtles.prg
	python3 tools/turtles/turtles_figures.py apps/turtles/turtles.s -o docs/images --map build/turtles.map

.PHONY: turtles turtles-run turtles-gfx turtles-profile turtles-music turtles-voice \
	turtles-balance turtles-figures
