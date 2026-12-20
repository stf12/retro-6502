# --- SID piano: a live SID instrument for the C64 (PAL) -----------------------
#   make sidpiano       build/sidpiano.prg
#   make sidpiano-run   open it in VICE
#
# Commodore 64 only: it plays the SID chip and reads the keyboard matrix.

build/sidpiano.prg: apps/sidpiano/sidpiano.s lib/sidplay.s
	@mkdir -p build
	ca65 -t c64 -g -I lib -l build/sidpiano.lst -o build/sidpiano.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -m build/sidpiano.map -Ln build/sidpiano.lbl -o $@ build/sidpiano.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

sidpiano: build/sidpiano.prg

sidpiano-run: build/sidpiano.prg
	$(call vice,$<)

.PHONY: sidpiano sidpiano-run

# --- songs: the tracker's files and the songs.s of the games and demos ---------
#   make sidpiano-asm FILE=/Volumes/KFF/tune OUT=build/songs.s
#                       a song saved by the tracker -> a songs.s (lib/sidplay.s)
#   make sidpiano-song SONGS=apps/flappy/songs.s SONG=game OUT=build/game
#                       a song of a songs.s -> a file the tracker opens
#                       (copy it to the SD card, without extension)
#   make sidpiano-info FILE=...      what is in a song file

sidpiano-asm:
	python3 tools/sidpiano/song.py to-asm "$(FILE)" -o "$(OUT)"

sidpiano-song:
	python3 tools/sidpiano/song.py from-asm "$(SONGS)" "$(SONG)" -o "$(OUT)"

sidpiano-info:
	python3 tools/sidpiano/song.py info "$(FILE)"

.PHONY: sidpiano-asm sidpiano-song sidpiano-info
