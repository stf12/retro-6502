#!/usr/bin/env python3
"""How much memory Flappy takes, part by part.

    make flappy-memory
    python3 tools/flappy/flappy_memory.py build/flappy.dbg [--json FILE]

Reads the debug file written by ld65 (--dbgfile): for every byte of the
program it knows the source file and line it came from. The bytes are
added up by part (game code, sound player, music, graphics, ...); the
labels of the data decide which part a byte of data belongs to.

Then the memory the game uses while it runs but does not load from the
file: the screen, the sprite frames and the charset, built at start; and
what is left free of the 64 KB.

Only the Python standard library is needed.
"""

import argparse
import json
import re
import sys

# data labels of flappy.s -> part; any other data of flappy.s is "tables"
GRAPHICS = {"our_chars", "bird_frames", "score_font"}
TEXTS = {"msg_first", "msg_lines", "lines_scr_lo", "lines_scr_hi",
         "lines_txt_lo", "lines_txt_hi", "menu_lo", "menu_hi"}

PARTS = [  # key, label, group
    ("header", "BASIC line SYS 2061 and load address", "header"),
    ("game", "game code (flappy.s)", "code"),
    ("player", "music and effects player (sound.s)", "code"),
    ("music", "music: 3 songs (songs.s)", "data"),
    ("effects", "sound effects and note table (sound.s)", "data"),
    ("scenery", "skyline and clouds (scenery.s)", "data"),
    ("logo", "title logo (logo.s)", "data"),
    ("graphics", "bird, pipes, ground, score digits", "data"),
    ("texts", "texts and their tables", "data"),
    ("tables", "other tables: stages, rows, clouds", "data"),
]


def read_dbg(path):
    recs = []
    for line in open(path):
        kind, _, rest = line.rstrip("\n").partition("\t")
        rec = dict(re.findall(r'(\w+)=("[^"]*"|[^,]+)', rest))
        rec = {k: v.strip('"') for k, v in rec.items()}
        rec["kind"] = kind
        recs.append(rec)
    return recs


def analyse(path):
    recs = read_dbg(path)
    files = {r["id"]: r["name"].split("/")[-1] for r in recs if r["kind"] == "file"}
    segs = {r["id"]: r for r in recs if r["kind"] == "seg"}
    spans = {r["id"]: r for r in recs if r["kind"] == "span"}
    syms = {r["name"]: int(r["val"], 16) for r in recs
            if r["kind"] == "sym" and "val" in r}
    labels = sorted((int(r["val"], 16), r["name"]) for r in recs
                    if r["kind"] == "sym" and r.get("type") == "lab")

    # every byte -> (source file, segment); our sources win over macro files
    owner = {}
    for r in recs:
        if r["kind"] != "line" or "span" not in r:
            continue
        src = files[r["file"]]
        ours = src in ("flappy.s", "sound.s", "songs.s", "scenery.s", "logo.s")
        for sid in r["span"].split("+"):
            sp = spans[sid]
            seg = segs[sp["seg"]]
            base = int(seg["start"], 16) + int(sp["start"])
            for a in range(base, base + int(sp["size"])):
                if a not in owner or ours:
                    owner[a] = (src, seg["name"])

    def label_of(addr):
        name = None
        for a, n in labels:
            if a > addr:
                break
            name = n
        return name

    sizes = {k: 0 for k, _, _ in PARTS}
    for addr, (src, seg) in owner.items():
        if seg == "BSS":
            continue
        if seg == "CODE":
            sizes["game" if src == "flappy.s" else "player"] += 1
        elif seg == "RODATA":
            if src == "songs.s":
                sizes["music"] += 1
            elif src == "sound.s":
                sizes["effects"] += 1
            elif src == "scenery.s":
                sizes["scenery"] += 1
            elif src == "logo.s":
                sizes["logo"] += 1
            else:
                lab = label_of(addr)
                if lab in GRAPHICS:
                    sizes["graphics"] += 1
                elif lab in TEXTS or re.fullmatch(r"L\d+_TXT", lab or ""):
                    sizes["texts"] += 1
                else:
                    sizes["tables"] += 1

    seg = {r["name"]: (int(r["start"], 16), int(r["size"], 16)) for r in segs.values()}
    sizes["header"] = 2 + seg["EXEHDR"][1]
    file_size = 2 + sum(seg[n][1] for n in ("EXEHDR", "CODE", "RODATA", "DATA"))
    if sum(sizes.values()) != file_size:
        sys.exit("the parts add up to %d bytes, the file is %d"
                 % (sum(sizes.values()), file_size))

    prog_start = seg["EXEHDR"][0]
    prog_end = seg["BSS"][0] + seg["BSS"][1]          # first free byte
    nchars = syms["CH_LOGO0"] + syms["NLOGOCHARS"]
    nsprites = (syms["HARDERDATA"] + 128 - syms["SPRDATA"]) // 64
    ram = [  # start, end (exclusive), name, kind
        (0x0000, 0x0400, "zero page, stack, KERNAL and BASIC work area", "system"),
        (syms["SCREEN"], syms["SCREEN"] + 1024, "screen (40 x 25) and sprite pointers", "built"),
        (prog_start, seg["CODE"][0], "BASIC line", "file"),
        (seg["CODE"][0], seg["RODATA"][0], "code", "file"),
        (seg["RODATA"][0], seg["BSS"][0], "data", "file"),
        (seg["BSS"][0], prog_end, "variables", "built"),
        (syms["SPRDATA"], syms["SPRDATA"] + nsprites * 64,
         "sprite frames (%d)" % nsprites, "built"),
        (syms["CHARSET"], syms["CHARSET"] + nchars * 8,
         "charset (%d characters)" % nchars, "built"),
        (0xA000, 0xC000, "BASIC ROM", "rom"),
        (0xD000, 0xE000, "I/O: VIC-II, SID, colour RAM, CIA", "io"),
        (0xE000, 0x10000, "KERNAL ROM", "rom"),
    ]
    ram.sort()
    free = []
    for lo, hi in ((0x0801, 0xA000), (0xC000, 0xD000)):
        a = lo
        for s, e, _, _ in ram:
            if e <= a or s >= hi:
                continue
            if s > a:
                free.append((a, s))
            a = max(a, e)
        if a < hi:
            free.append((a, hi))
    used = sum(e - s for s, e, _, k in ram if k in ("file", "built"))
    zp = sorted({syms[n] for n in ("rowptr", "songptr", "patptr", "sfxptr", "dst", "src")})

    return {
        "file_size": file_size,
        "parts": [{"key": k, "label": lab, "group": g, "bytes": sizes[k]}
                  for k, lab, g in PARTS],
        "variables": seg["BSS"][1],
        "ram": [{"start": s, "end": e, "name": n, "kind": k} for s, e, n, k in ram],
        "free": [{"start": s, "end": e} for s, e in free],
        "used": used,
        "free_total": sum(e - s for s, e in free),
        "zero_page": [[a, a + 1] for a in zp],
        "blocks": (file_size + 253) // 254,
    }


def report(m):
    print("build/flappy.prg: %d bytes, %d blocks on a 1541 disk"
          % (m["file_size"], m["blocks"]))
    for g in ("header", "code", "data"):
        parts = [p for p in m["parts"] if p["group"] == g]
        tot = sum(p["bytes"] for p in parts)
        print("  %-44s %5d  %5.1f %%" % (g, tot, 100 * tot / m["file_size"]))
        for p in parts:
            if g != "header":
                print("    %-42s %5d  %5.1f %%" % (p["label"], p["bytes"],
                                                  100 * p["bytes"] / m["file_size"]))
    print("\nIn memory while it runs:")
    for r in m["ram"]:
        print("  $%04X-$%04X  %6d  %s" % (r["start"], r["end"] - 1,
                                         r["end"] - r["start"], r["name"]))
    print("  used by the game: %d bytes (%.1f %% of 64 KB)"
          % (m["used"], 100 * m["used"] / 65536))
    print("  free RAM: %d bytes in %s" % (m["free_total"], ", ".join(
        "$%04X-$%04X" % (f["start"], f["end"] - 1) for f in m["free"])))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("dbg")
    ap.add_argument("--json", help="write the summary here (for the figures)")
    args = ap.parse_args()
    m = analyse(args.dbg)
    report(m)
    if args.json:
        with open(args.json, "w") as f:
            json.dump(m, f, indent=1)
            f.write("\n")


if __name__ == "__main__":
    main()
