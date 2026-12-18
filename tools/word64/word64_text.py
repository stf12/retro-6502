#!/usr/bin/env python3
"""Word64 texts on the Mac: a SEQ file (PETSCII) to a UTF-8 text file and back.

    python3 tools/word64/word64_text.py to-txt LETTER            -> LETTER.txt
    python3 tools/word64/word64_text.py to-seq letter.txt        -> LETTER
    python3 tools/word64/word64_text.py to-txt LETTER -o x.txt   (any output name)

Word64 saves a text as it is in memory: PETSCII, the C64's character set in
its lowercase mode, with a return (13) at the end of each paragraph. Opened
as it is on the Mac, upper and lower case come out swapped and the capitals
as strange characters: in PETSCII "a" is 65 (ASCII "A") and "A" is 193.

to-txt
    The SEQ file as it comes from the SD card of the Kung Fu Flash or the
    SD2IEC: the bare file, or a PC64 container (.S00 / .P00, a 26-byte header
    that starts with "C64File"), which is skipped. Out comes UTF-8 text with
    a line feed at the end of each paragraph. The few characters ASCII does
    not have become their Unicode look-alikes (pound sign, arrows), and the
    graphic characters (typed in Word64 with f3 and C=) the ones Unicode has
    for them, partly in its "Symbols for Legacy Computing" block: a recent
    font is needed to see those (Menlo has most, not all).

to-seq
    A text written on the Mac, back to PETSCII for Word64. Line ends of any
    kind (LF, CR LF, CR) become returns, a tab becomes a space. Characters
    the C64 cannot show are replaced by the nearest it has, letters with
    accents by the letter without (è becomes e), and the script says how
    many of each it replaced. The default output name is the input's, without
    ".txt", in capitals: the way the SD card holds a file saved by the C64.

A text that goes Mac -> C64 -> Mac or C64 -> Mac -> C64 comes back the same,
apart from the replacements above.
"""

import argparse
import collections
import os
import sys
import unicodedata

CR = 13

# PETSCII (lowercase mode) -> Unicode
TO_UNI = {CR: "\n"}
for b in range(0x20, 0x40):
    TO_UNI[b] = chr(b)                      # space, digits, signs: as ASCII
TO_UNI[0x40] = "@"
for i in range(26):
    TO_UNI[0x41 + i] = chr(ord("a") + i)    # unshifted: lower case
    TO_UNI[0xC1 + i] = chr(ord("A") + i)    # with SHIFT: capitals
    TO_UNI[0x61 + i] = chr(ord("A") + i)    # (other codes of the capitals)
TO_UNI.update({0x5B: "[", 0x5C: "£", 0x5D: "]", 0x5E: "↑", 0x5F: "←", 0xA0: " "})
# The graphic characters of the lowercase set ($A1-$BF: C= + a key, typed in
# Word64 with f3; $C0, $DB-$DF: SHIFT + a sign), as Unicode maps them, some
# in its "Symbols for Legacy Computing" block (U+1FB00).
GRAPHICS = {
    0xA1: 0x258C, 0xA2: 0x2584, 0xA3: 0x2594, 0xA4: 0x2581, 0xA5: 0x258F, 0xA6: 0x2592,
    0xA7: 0x2595, 0xA8: 0x1FB8F, 0xA9: 0x1FB99, 0xAA: 0x1FB87, 0xAB: 0x251C, 0xAC: 0x2597,
    0xAD: 0x2514, 0xAE: 0x2510, 0xAF: 0x2582, 0xB0: 0x250C, 0xB1: 0x2534, 0xB2: 0x252C,
    0xB3: 0x2524, 0xB4: 0x258E, 0xB5: 0x258D, 0xB6: 0x1FB88, 0xB7: 0x1FB82, 0xB8: 0x1FB83,
    0xB9: 0x2583, 0xBA: 0x2713, 0xBB: 0x2596, 0xBC: 0x259D, 0xBD: 0x2518, 0xBE: 0x2598,
    0xBF: 0x259A, 0xC0: 0x2500, 0xDB: 0x253C, 0xDC: 0x1FB8C, 0xDD: 0x2502, 0xDE: 0x1FB96,
    0xDF: 0x1FB98,
}
for b, u in GRAPHICS.items():
    TO_UNI[b] = chr(u)
    if 0xC0 <= b:
        TO_UNI[b - 0x60] = chr(u)           # $60, $7B-$7F: the same characters

# Unicode -> PETSCII: the inverse, then what ASCII has and PETSCII has not
TO_PET = {u: b for b, u in TO_UNI.items() if not 0x60 <= b <= 0x7F and b != 0xA0}
EXTRA = {"\t": " ", "\\": "/", "{": "(", "}": ")", "~": "-", "`": "'", "^": "↑",
         "_": "▁", "|": "│",
         "‘": "'", "’": "'", "“": '"', "”": '"', "–": "-", "—": "-", "…": "...",
         "\u00a0": " ", "│": "|", "«": '"', "»": '"'}

PRIVATE = 0xE000        # a byte with no character: U+E000 + byte, to keep it


def seq_to_text(data):
    if data[:7] == b"C64File" and len(data) >= 26:
        data = data[26:]                    # PC64 container: the header goes
    return "".join(TO_UNI.get(b, chr(PRIVATE + b)) for b in data)


def text_to_seq(text):
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    out = bytearray()
    replaced = collections.Counter()
    for ch in text:
        if ch in TO_PET:
            out.append(TO_PET[ch])
            continue
        o = ord(ch)
        if PRIVATE <= o < PRIVATE + 256:     # a byte kept by to-txt
            out.append(o - PRIVATE)
            continue
        sub = EXTRA.get(ch)
        if sub is None:                     # an accent: the letter without it
            base = unicodedata.normalize("NFKD", ch)
            base = "".join(c for c in base if not unicodedata.combining(c))
            sub = base if base and all(c in TO_PET for c in base) else "?"
        if ch not in ("\t",):
            replaced[(ch, sub)] += 1
        for c in sub:
            out.append(TO_PET.get(c, 0x3F))
    return bytes(out), replaced


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("direction", choices=("to-txt", "to-seq"))
    ap.add_argument("input")
    ap.add_argument("-o", "--output")
    args = ap.parse_args()

    if args.direction == "to-txt":
        data = open(args.input, "rb").read()
        text = seq_to_text(data)
        out = args.output or args.input + ".txt"
        with open(out, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        print("%s: %d bytes, %d paragraphs -> %s" % (args.input, len(data), text.count("\n"), out))
    else:
        text = open(args.input, encoding="utf-8").read()
        data, replaced = text_to_seq(text)
        if args.output:
            out = args.output
        else:
            base = os.path.basename(args.input)
            if base.lower().endswith(".txt"):
                base = base[:-4]
            out = os.path.join(os.path.dirname(args.input), base.upper())
        open(out, "wb").write(data)
        print("%s -> %s: %d bytes, %d paragraphs" % (args.input, out, len(data), data.count(CR)))
        for (ch, sub), n in sorted(replaced.items(), key=lambda x: -x[1]):
            print("  %r replaced by %r: %d time%s" % (ch, sub, n, "" if n == 1 else "s"))
        if len(data) > 43000:
            print("  note: longer than Word64's memory (about 43 KB): only the start will load")
    return 0


if __name__ == "__main__":
    sys.exit(main())
