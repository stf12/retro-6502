# Word64 (Commodore 64): developer manual

How Word64 is built. How to use it is in the user manual, [word64.md](word64.md).

Source: `apps/word64/word64.s`. Build with `make word64`, try it with `make word64-run` (VICE).

## 1 Memory

```
$0801   BASIC line (10 SYS ...) and the program, about 7.8 KB
        variables (BSS) and the PETSCII -> screen code table
BUFBEG  the text, up to $CFFF: about 42 KB
$D000   I/O
$E000   KERNAL ROM, and under it, in RAM, the clipboard (8000 bytes)
```

The BASIC ROM is switched off at start (see *2 Start-up*), so the text buffer runs in one piece
from the end of the program to `$CFFF`. The KERNAL stays on: its interrupt scans the keyboard and
`GETIN` returns the keys, already decoded in PETSCII. `run/stop` + `restore` still works: the
KERNAL switches BASIC back on before its warm start.

## 2 Start-up

The first lines of the program set up the machine. Each writes a register of the hardware or a
variable of the KERNAL; when Word64 quits, `main` puts the usual values back.

| Address | Value | Usual | What it does |
|---|---|---|---|
| `$01` (`CPU_PORT`) | `$36` | `$37` | BASIC ROM off, RAM at `$A000-$BFFF`; KERNAL and I/O stay on |
| `$D018` (`VIC_MEM`) | `$17` | `$15` | screen at `$0400`, characters at `$1800`: the lowercase / uppercase set |
| `$0291` (`MODE`) | `$80` | `$00` | `SHIFT` + `C=` does not change the character set |
| `$028A` (`RPTFLG`) | `$80` | `$00` | every key repeats when held, not only the cursor keys, space and `del` |
| `$CC` (`BLNSW`) | `1` | `0` | no KERNAL cursor: Word64 draws its own (`blink`) |
| `$C6` (`NDX`) | `0` | | the keyboard buffer emptied: keys typed while loading are forgotten |
| `$D020` / `$D021` | `COL_BORDER` / `COL_BACK` | | border and background colours |

**`$01`, the 6510's port.** Its bits choose what the CPU sees in three areas: bit 0 (LORAM) the BASIC
ROM or RAM at `$A000-$BFFF`, bit 1 (HIRAM) the KERNAL ROM at `$E000-$FFFF`, bit 2 (CHAREN) the I/O
(VIC, SID, CIAs) at `$D000-$DFFF`. Word64 clears only bit 0: it needs the KERNAL for the keyboard and
the disk, and the I/O for the screen, which is why the buffer stops at `$D000`. Only paste switches
the KERNAL off too (`$35`, with `sei`), for a moment, to read the clipboard in the RAM under it.

**`$D018`, the VIC's memory pointers.** Bits 4-7 are the screen's place in 1 KB steps (`1`:
`$0400`), bits 1-3 the characters' in 2 KB steps (`%011`: `$1800`). At `$1000-$1FFF` the VIC sees
the character ROM: its first half is the uppercase / graphics set (`$15`, the usual one), the second
the lowercase / uppercase set. This is what `SHIFT` + `C=` does, and `MODE` stops it from undoing it.

Then `clear_bss` sets the variables to 0 (the loader does not), the NMI vector in the RAM under the
KERNAL is pointed to an `rti` (for a `restore` while paste has the KERNAL off), and the screen-code
table and the colours are made.

## 3 The gap buffer

**Why not a plain array.** If the text were one block with no holes, typing a letter near the start
of 40 KB of text would mean moving 40,000 bytes up by one to make room: about half a second per key
on the C64. Deleting would move them all back.

**The idea.** The text is kept in one block of memory with a hole, the *gap*, exactly where the
cursor is. The text before the cursor sits at the start of the buffer, the text after it at the end,
and the free space is in the middle:

![A 16-byte gap buffer holding HELLO WORLD in four states: the start, after typing BIG, after del, after a cursor move to the left](images/word64-gap.svg)

Two pointers mark the gap: `gs` (gap start, the first free byte) and `ge` (gap end, the first
character after the cursor). Then:

- **Typing** writes the character at `gs` and moves `gs` up: one byte written, whatever the length
  of the text. `WORLD` does not move.
- **`del`** moves `gs` down: the character before the cursor is now in the gap, so it is no longer
  part of the text. Nothing is copied. **`inst`** does the same on the other side: it moves `ge` up.
- **Moving the cursor** moves the gap with it: a step to the left copies the character at `gs - 1`
  to `ge - 1` and moves both pointers down; a step to the right is the opposite. One step, one byte.
  A jump (`f2`, `f8`, up, down, a page) copies the whole stretch of text between the cursor and its
  target across the gap, in one block (`move_gap_to`, with `copy_up` / `copy_down`).

The price is paid elsewhere, in two places:

- A long jump copies every character it passes, about 20 cycles each (a loop with `(zp),y`, a page
  at a time, that also counts the `return`s). `f2` / `f8` on a full 43 KB buffer take 1.2 to 1.6
  seconds, the redraw included; on a letter of 5 KB, a fraction of a second. Arrows, up and down, a
  page, cost nothing noticeable.
- Whoever reads the text (to draw it) must jump over the gap: when the reading pointer reaches
  `gs`, routine `advance` moves it to `ge`.

The free bytes on the status line are the size of the gap, `ge - gs`. When `gs` reaches `ge`, the
buffer is full. `para` counts the `return`s before the cursor, kept up to date by every step: it is
the line number on the status line.

Two kinds of position are used:

- a **physical** position is an address in the buffer, never inside the gap: an address that
  reaches `gs` jumps to `ge` (routine `advance`). The cursor is `ge`; the end of the text is
  `$D000`. Physical positions keep the order of the text, so they can be compared.
- a **logical** position is the number of characters before it. It does not change when the gap
  moves, so the first line on the screen (`top_off`) is kept this way.

## 4 Lines

`scan_line` reads one screen line from a physical position: up to 39 characters. Then:

- a `return` ends the line;
- after 39 characters, a space or a `return` that follows still belongs to the line: it is drawn in
  column 39 as a blank, so the cursor can always be shown on it;
- else the line breaks after the last space it holds, or, if it has none, after 39 characters.

It returns the characters, their positions, how many characters the line takes, where the next one
starts (or "none" at the end of the text) and the column of the cursor, if the cursor is on it.

`layout` calls it 24 times from `top_off` and draws each line, so the whole screen is laid out
again after every key. Keys typed faster than a redraw are all handled before the next one.

To go backwards (a line up from the top of the screen, page up), `line_start_of` finds the start
of the paragraph, the character after the previous `return`, and lays lines out from there until
it reaches the line that holds the position.

## 5 Scrolling

After a key, `refresh` makes sure the cursor is on the screen:

- if it is before the first line, that line becomes the line of the cursor;
- if it is just below the last line, the screen moves up by one line;
- if it is further down (`f8`), the line of the cursor goes to the middle of the screen.

An edit on the first row can change where that row starts (deleting at its start can pull a word
back into the line above): then the start is computed again from its paragraph. The same happens
after an edit *above* the first row, which is possible only when keys come faster than a redraw
(`f2`, a few letters and `f8` in a row): the text under `top_off` has moved.

## 6 The disk

The KERNAL does the work on the serial bus; the program opens two files on drive 8:

- logical file 15, secondary address 15: the **command channel**. Its name is a command for the
  drive (`s0:name` scratches a file), and reading it gives the drive's last message, as text:
  `00, ok,00,00`, `62, file not found,00,00`... `read_err` reads it after each step and turns the
  first two digits into a number: 20 or more is an error.
- logical file 2, secondary address 2: the **text**, opened as `name,s,w` (write a SEQ file) or
  `name,s,r` (read it).

**Save** (`cmd_save`): scratch the old file, open `name,s,w`, check the error channel, then
`CHKOUT 2` and one `CHROUT` per character, first the text before the gap and then the text after
it; `CLOSE 2` and check the error channel again. The old file is scratched first, not replaced with
`@0:name`, because the replace command has a bug on some 1541 drives. The price: if the save fails
after the scratch, the old file is gone (the text is still in memory: save it again).

**Load** (`cmd_load`): open `name,s,r` and check the error channel; only if the file is there, the
buffer is emptied and `CHKIN 2` / `CHRIN` read the file into it, from `BUFBEG` up, counting the
`return`s, until the end of the file (bit 6 of `STATUS`, `$90`, set with the last byte) or the end
of the buffer. Then one `move_gap_to(0)` moves the whole text to the end of the buffer, with the
cursor at the start.

**Directory** (`cmd_dir`): the drive sends `$` as a BASIC program (load address; then for each line
a link, the number of blocks and the text up to a 0). The program reads it with `CHRIN` and writes
each line on the screen, skipping the control codes (the header is in reverse video).

Two details that matter on the real machine:

- `STATUS` keeps the "end of file" bit of the last read. Before each read from the drive the
  program clears it (`lda #0 / sta $90`), otherwise the next read of the error channel would stop
  after one character.
- Every path, errors included, ends with `CLRCHN` and `CLOSE` of both files: a write file left open
  on the drive becomes a "splat" file (`*seq` in the directory).

If no drive answers, `OPEN` sets bit 7 of `STATUS` (device not present) or `CHKIN` returns an
error: the program says `Drive 8 is not answering`.

## 7 The menu bar

**The tap.** For the KERNAL `C=` is a modifier, like `SHIFT`: alone it gives no key, so `GETIN`
never sees it. But at every keyboard scan (60 times a second) the KERNAL writes the modifiers held
down into `$028D`: bit 0 `SHIFT`, bit 1 `C=`, bit 2 `CTRL`. While the program waits for a key,
`cbm_tap` looks at bit 1:

- `C=` goes down: remember it (`cbm_down`), no key yet (`cbm_spoil = 0`);
- a key comes while it is down (`C=` + a letter): the main loop sets `cbm_spoil`;
- `C=` goes up: it was a tap if no key came in between.

**The shortcuts.** With `C=` held, the KERNAL gives the graphic characters of the keyboard, `$A1`
to `$BF` (`C=` + `S` is `$AE`, `C=` + `O` is `$B9`...). Word64 takes some of them as commands, in
the same table as the other keys (`key_codes`), and ignores the others instead of typing them.

**The menus.** A menu is a list of items, and each item is just a key: `item_key` holds `C=` + `O`
for Open, `f8` for End of text. Choosing an item closes the menu, redraws the text and passes that
key to `do_key`, as if it had been typed. So the menus add no command of their own, and a new
command needs one line in the key table and one in a menu.

The bar is drawn on row 0 over the status line, the open menu over the first rows of the text,
reversed, with the chosen item and the open menu's title not reversed. Closing the menu, or
changing menu, just asks for a full redraw (`dirty`), which puts back the text and the status line.

## 8 Blocks and the clipboard

The block is the mark (`mark_off`, a logical position, so the gap can move under it) and the cursor,
whichever comes first: `block_range` gives the two ends. Moves keep it; `edited`, called by every
change to the text, ends it, and so do copy, cut, `C=` + `B` and `run/stop`. While it is on,
`status` draws the SELECT line instead of the usual one. To show it, `layout` turns its ends into physical positions and
reverses each character whose position (`poslo` / `poshi`, from `scan_line`) is between them.

**The clipboard lives under the KERNAL ROM.** The C64 has RAM under every ROM. A write to
`$E000-$FFFF` always goes to that RAM, even with the ROM on; a read gives the ROM, unless the
program switches it off. So:

- **copy** (`clip_block`) walks the block over the gap (with `advance`) and writes each character
  to `$E000` up, counting the `return`s;
- **cut** copies, moves the cursor to the end of the block, then moves `gs` back by its size: the
  block is in the gap. `para` loses the `return`s it held;
- **paste** switches the KERNAL ROM off (`$01 = $35`, BASIC and KERNAL off, I/O on) with
  interrupts off (`sei`: the KERNAL interrupt routine is not there any more), copies the clipboard
  into the gap at the cursor, then turns the ROM and the interrupts back on. 8000 bytes take about a
  tenth of a second.

With the ROM off, a `restore` (NMI) would jump through the vector at `$FFFA` in RAM: at start the
program puts there the address of an `rti`, so nothing happens. That is why the clipboard stops at
8000 bytes, below the vectors.

## 9 Search

The text to find is kept as typed (`find_buf`) and "folded" (`find_fold`): the letters with `SHIFT`
(`$C1-$DA`) become the ones without (`$41-$5A`), and every character of the text is folded the
same way before the comparison. That makes upper and lower case the same.

`search` looks from a logical position up to the last place a match can start (the length of the
text minus the length of what it looks for), then, if asked, from the start. `scan` walks the text
with `rp` over the gap; it compares the first character, which is fast and fails almost everywhere,
and only when it matches, the others, with a second pointer (`qp`, moved by `advance_q`), so a
match can also straddle the gap. A search through a full 43 KB text takes about four seconds,
through a letter of a few KB a fraction of a second.

**Replace** finds the next one from the cursor, makes it the block, redraws and asks. To replace,
the cursor is already at its start: `ge` moves forward by its length (the old text goes into the
gap) and the new text is typed in with `insert_char`. The next search starts after the new text,
so replacing `a` with `aa` does not loop.

## 10 The file browser

`file_list` reads the directory (`$`, as for `C=` + `D`) and keeps the SEQ and the PRG files. It
needs memory for the list, and there is some that is always free: the gap. Each file takes 20
bytes there (the name's length, the 16 bytes of the name, the blocks, the type), from `gs` up, as
many as fit (at most 255). Nothing is lost: the gap holds no text, and opening a file empties the buffer anyway.

A line of the directory is the blocks, then text like `   "letter"          seq`: `seq_entry`
takes what is between the two quotes as the name and the three letters after the spaces as the
type. The first line (the disk's name, between quotes too) is skipped; the last one, `blocks
free.`, has no quotes. A "splat" file (`*seq`, not closed properly) is not listed.

`choose_file` draws the list (`draw_list`) like a menu, the chosen item reversed in yellow, and
`list_top` follows the chosen item when it goes past the first or the last row. The chosen name is
copied into `ename`, where the name typed on the status line would be, so the load itself is the
same code as before. The file is opened with its type, `name,s,r` or `name,p,r`: a 1541 refuses
to read a PRG file as SEQ (`64, file type mismatch`). A name typed by hand is tried as SEQ, and
after a 64 once more as PRG. The Kung Fu Flash does not look at the type at all.

## 11 Graphic characters

With `C=` held, the KERNAL gives the graphic character of the key, `$A1` to `$BF`: the codes Word64
normally takes as shortcuts. `f3` flips `gfx_on`; while it is set, `do_key` inserts those codes
like letters before looking at the table of commands, and ignores `run/stop`, and the main loop
does not look for a tap on `C=`. The status line's colour (in the colour RAM, row 0) is chosen by
`status` at each redraw: `COL_GFX`, light green, or `COL_STATUS`. On the screen they need nothing
new: `petscr` already turns `$A0-$BF` into the screen codes `$60-$7F`.

`SHIFT` + `£` / `@` give `$A9` / `$BA`, in the same range, so they too are typed only with `f3`. The
other graphic codes, `$C0` and `$DB-$DF` (`SHIFT` + `*` `+` `-` `↑`, `C=` + `-` `*`), are above
`$BF`: they are not commands and are inserted like letters, `f3` or not.

## 12 Testing

Two test benches, both outside the repository, both against a model of the same rules written in
Python:

- **VICE**, driven through its remote monitor (step 1): 1600 random keys on short texts and three
  texts of 110 lines with random moves, page up and down included. It ran with the free Open ROMs of
  the MEGA65 in place of the Commodore ROMs; their disk routines do not work with VICE's drive
  emulation, so the disk could not be tested there.
- **A 6502 simulator** (py65) running `word64.prg` as it is (step 2), with the KERNAL's keyboard and
  file routines replaced by Python: a drive with files, an error channel, a directory, write
  protection and a drive that does not answer. It checks save, save over an existing file, new, load,
  file not found, the name prompt, write protect, a file longer than the buffer, the directory in
  pages and run/stop, quit. Being fast, it also ran the random-key test again: 40 short texts of
  1500 keys and 16 texts of 320 lines with 300 random moves each. It found the edit above the first
  row described in *5 Scrolling*.
- The menu bar in the same simulator: the tap on `C=` (bit 1 of `$028D` set, then cleared), `C=` +
  a key that is not a tap, run/stop, the moves in and between the menus, the items and all the
  shortcuts.
- Blocks and search (step 4), with the simulator showing the KERNAL ROM at `$E000-$FFFF` whenever
  bit 1 of `$01` is set, as the C64 does, so a paste that forgot to switch the ROM off would paste
  ROM bytes. Copy, cut across a `return`, paste, select all, a block too big, no room, the block
  ended by an edit or `run/stop`; find from the cursor, next, from the top, not found, a match
  straddling the gap; replace with `Y`, `N`, `A`, `run/stop`, and with nothing. The random-key test
  gained copy, cut and paste in its model: 44 more texts, 6 of them of about 330 lines.
- The file browser in the simulator: SEQ and PRG files listed with their types (a simulated 1541
  refuses the wrong type; a simulated Kung Fu Flash lists everything as PRG), the sizes, choosing
  and opening, a typed PRG name retried as PRG,
  `(type a name)`, `run/stop`, a list of 40 files scrolling both ways, no drive, and a gap too small
  for the whole list. The Mac script: the file `TEST1` saved by the real C64 on the Kung Fu Flash
  converts to text and back to the same bytes; a text with accents and typographic signs converts
  and opens in Word64.
- Graphic characters in the simulator: the green status line, `C=` + keys typed (no shortcut, no
  menu, `run/stop` ignored), the other keys, back with `f3`, and a text with graphics saved and
  converted to the Mac and back. Every byte Word64 can type goes to the Mac and back the same.

The serial bus itself is the KERNAL's job, so the last check is on the real machine.
