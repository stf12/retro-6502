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
		$(MERRY_DIR)/sound.s $(MERRY_DIR)/songs.s
	@mkdir -p build
	ca65 -I $(MERRY_DIR) -o build/merry-sid.o $<
	ld65 -C $(MERRY_DIR)/merry-sid.cfg -o $@ build/merry-sid.o
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

build/merry-christmas-26.wav: build/merry-christmas-26.sid tools/merry-christmas-26/sid2wav.py $(PY)
	$(PY) tools/merry-christmas-26/sid2wav.py $< $@

merry-songs: $(MERRY_DIR)/songs.s
merry-sid: build/merry-christmas-26.sid
merry-wav: build/merry-christmas-26.wav

.PHONY: merry-songs merry-sid merry-wav
