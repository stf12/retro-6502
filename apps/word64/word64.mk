# --- Word64: a word processor for the C64 ------------------------------------------
#   make word64         build/word64.prg
#   make word64-run     open it in VICE
#   make word64-txt FILE=path/LETTER       a text saved by Word64 -> path/LETTER.txt
#   make word64-seq FILE=path/letter.txt   a text from the Mac -> path/LETTER, for Word64
#
# Commodore 64 only: screen memory, KERNAL keyboard (GETIN), RAM under BASIC.

build/word64.prg: apps/word64/word64.s
	@mkdir -p build
	ca65 -t c64 -g -l build/word64.lst -o build/word64.o $<
	ld65 -C c64-asm.cfg -u __EXEHDR__ -m build/word64.map -Ln build/word64.lbl \
		-o $@ build/word64.o c64.lib
	@echo "Built $@ ($$(wc -c < $@ | tr -d ' ') bytes)"

word64: build/word64.prg

word64-run: build/word64.prg
	$(call vice,$<)

# Word64 saves PETSCII; tools/word64/word64_text.py converts to and from UTF-8.
word64-txt:
	python3 tools/word64/word64_text.py to-txt "$(FILE)"

word64-seq:
	python3 tools/word64/word64_text.py to-seq "$(FILE)"

.PHONY: word64 word64-run word64-txt word64-seq
