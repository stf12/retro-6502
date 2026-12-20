# retro-6502 — 6502 programs for the Chiplab board, the C64 and the Apple I
#
# The rules live next to what they build:
#   chiplab/chiplab.mk   Chiplab board: hello world, run/trace on the board
#   c64/c64.mk           Commodore 64: hello world, VICE
#   apple1/apple1.mk     Apple I: hello world, BASIC and programs in MAME
#   apps/calc/calc.mk    the calculator, for Chiplab and C64
#   apps/sidpiano/sidpiano.mk  the SID piano, C64 only
#   apps/flappy/flappy.mk      Flappy, a game for the C64
#   apps/turtles/turtles.mk    Defender of the Turtles, a game for the C64
#   apps/turtles/intro/intro.mk  its intro (poster, instructions) and the disk
#   apps/word64/word64.mk      Word64, a word processor for the C64
#   apps/merry-christmas-26/merry.mk  merry-christmas-26, a Christmas demo for the C64
#   firmware/firmware.mk firmware for the ATmega32U4 MCU on Chiplab board
#
# Run make from this folder: all paths are relative to it.
# `make` alone builds the Chiplab hello world (build/hello.bin).

PY := .venv/bin/python

include chiplab/chiplab.mk
include c64/c64.mk
include apple1/apple1.mk
include apps/calc/calc.mk
include apps/sidpiano/sidpiano.mk
include apps/flappy/flappy.mk
include apps/turtles/turtles.mk
include apps/turtles/intro/intro.mk
include apps/word64/word64.mk
include apps/merry-christmas-26/merry.mk
include firmware/firmware.mk

.DEFAULT_GOAL := all
all: build/$(PROG).bin

# Python environment for the host tools. `make setup` always runs pip, so
# packages added to PY_PACKAGES later reach an existing .venv too.
PY_PACKAGES := pyserial py65 pygame-ce pyresidfp pillow

setup: $(PY)
	.venv/bin/pip install --quiet $(PY_PACKAGES)

$(PY):
	python3 -m venv .venv
	.venv/bin/pip install --quiet $(PY_PACKAGES)

# The shared music player (lib/sidplay.s): does every song of every program
# still play the same, SID write by SID write? See docs/sidplay.md.
sidplay-check: $(PY)
	$(PY) tools/sidplay/sidplay_check.py --check tools/sidplay/reference.json

# After a change to the music on purpose: record the new reference.
sidplay-ref: $(PY)
	$(PY) tools/sidplay/sidplay_check.py --save tools/sidplay/reference.json

clean:
	rm -rf build

.PHONY: all setup clean sidplay-check sidplay-ref
.PRECIOUS: build/%.o
