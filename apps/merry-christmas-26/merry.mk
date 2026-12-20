# --- merry-christmas-26: a Christmas demo for the C64 (PAL) --------------------
#   make merry-songs        regenerate apps/merry-christmas-26/songs.s from
#                           tools/merry-christmas-26/compose.py (the arrangement)
#   make merry-sid          build/merry-christmas-26.sid: the music for any SID player
#   make merry-wav          build/merry-christmas-26.wav: the music rendered by reSID,
#                           the real player running in py65 (about 2 minutes of audio)
#
# A Nordic village in the snow, Santa's sleigh going back and forth,
# Jingle Bells and We Wish You a Merry Christmas on the SID.

MERRY_DIR = apps/merry-christmas-26

$(MERRY_DIR)/songs.s: tools/merry-christmas-26/compose.py
	python3 $<

build/merry-christmas-26.sid: $(MERRY_DIR)/merry-sid.s $(MERRY_DIR)/merry-sid.cfg \
		$(MERRY_DIR)/sound.s $(MERRY_DIR)/songs.s lib/sidplay.s
	@mkdir -p build
	ca65 -I lib -I $(MERRY_DIR) -o build/merry-sid.o $<
	ld65 -C $(MERRY_DIR)/merry-sid.cfg -o $@ build/merry-sid.o
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

build/merry-christmas-26.wav: build/merry-christmas-26.sid tools/merry-christmas-26/sid2wav.py $(PY)
	$(PY) tools/merry-christmas-26/sid2wav.py $< $@

merry-songs: $(MERRY_DIR)/songs.s
merry-sid: build/merry-christmas-26.sid
merry-wav: build/merry-christmas-26.wav

.PHONY: merry-songs merry-sid merry-wav

# --- the demo ---------------------------------------------------------------------
#   make merry-scene        regenerate apps/merry-christmas-26/scene.s from
#                           tools/merry-christmas-26/scene.py (the picture)
#   make merry              build/merry-christmas-26.prg
#   make merry-run          open it in VICE

MERRY_SRC = $(MERRY_DIR)/merry.s $(MERRY_DIR)/sound.s lib/sidplay.s $(MERRY_DIR)/songs.s $(MERRY_DIR)/scene.s

$(MERRY_DIR)/scene.s: tools/merry-christmas-26/scene.py
	python3 $<

build/merry-christmas-26.prg: $(MERRY_SRC)
	@mkdir -p build
	ca65 -t c64 -g -I lib -I $(MERRY_DIR) -l build/merry.lst -o build/merry.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -m build/merry.map -Ln build/merry.lbl \
		-o $@ build/merry.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

merry-scene: $(MERRY_DIR)/scene.s
merry: build/merry-christmas-26.prg

merry-run: build/merry-christmas-26.prg
	$(call vice,$<)

.PHONY: merry-scene merry merry-run

# --- the figures of docs/merry-christmas-26.md --------------------------------------
#   make merry-figures      redraw the SVG figures from the demo's data
#   make merry-screenshot   docs/images/merry-christmas-26.png, without VICE
#                           (snapshot.py: the program in py65, a simple VIC-II)

merry-figures:
	python3 tools/merry-christmas-26/merry_figures.py

merry-screenshot: build/merry-christmas-26.prg $(PY)
	$(PY) tools/merry-christmas-26/snapshot.py --scale 1 $< build/merry.lbl \
		docs/images/merry-christmas-26.png 2400

.PHONY: merry-figures merry-screenshot
