# Word64 (Commodore 64)

A word processor for the C64, built step by step. Step 1 is the text engine: typing, editing,
word wrap and scrolling. Step 2 is the disk: load and save, the directory. Step 3 is the menu
bar. Blocks, search and printing come next.

Source: `c64/word64/word64.s`. Build with `make word64`, try it with `make word64-run`
(VICE) or copy `build/word64.prg` to the real machine and `RUN` it.

1. [How to use the program](#1-how-to-use-the-program)
2. [How it is built](#2-how-it-is-built)

---

# 1. How to use the program

The first row is the **status line**:

```
 letter-to-anna  * L12    C5  Free 45429
```

- the name of the text, once it has been loaded or saved (before that, `Word64`);
- `*` when the text has changes that are not saved;
- `L`: the line the cursor is on, counted in paragraphs (lines ended by `return`);
- `C`: the column;
- the bytes still free.

The 24 rows below show the text.
A line wraps on whole words: a word that does not fit goes to the next line. A word longer than a
line is cut at column 39.

The program uses the lowercase character set: letters are lowercase, with `SHIFT` capitals.

| Keys | Action |
|------|--------|
| letters, digits, signs | insert at the cursor |
| `return` | end the paragraph |
| `del` | delete the character before the cursor |
| `inst` (`SHIFT` + `del`) | delete the character under the cursor |
| cursor keys | move; up and down keep the column |
| `home` | start of the line |
| `clr` (`SHIFT` + `home`) | end of the line |
| `f1` / `f7` | page up / page down |
| `f2` / `f8` | start / end of the text |
| `C=` + `O` | open (load) a text |
| `C=` + `S` | save the text |
| `C=` + `D` | the directory of the disk |
| `C=` + `N` | a new, empty text |
| `C=` + `Q` | quit (asks first if the text is not saved) |
| `C=` (a tap), `run/stop` | the menu bar |

Every key repeats when held, `del` and the cursor keys included. When the buffer is full the
border flashes and the character is not inserted.

## The menu bar

A tap on the `C=` key (press and release it, with no other key) opens the menu bar in place of the
status line; `run/stop` opens it too. The first menu opens below its title:

```
 File  Go
 New          C=N
 Open...      C=O
 Save...      C=S
 Directory    C=D
 Quit         C=Q
```

- left / right: the other menu (File, Go);
- up / down: an item;
- `return`: do it;
- `C=` again, or `run/stop`: close the menu.

The **Go** menu has the moves: start and end of the text (`f2` / `f8`), page up and down (`f1` /
`f7`). The other function keys, `f3` to `f6`, are free for later.

Every item shows its shortcut. `C=` + a letter is a command, like the Command key on a Mac, so the
graphic characters that `C=` + a letter gives on the C64 cannot be typed in Word64.

In VICE the `C=` key is usually the left `Ctrl` key of the computer (and the C64's `CTRL` is
`Tab`), but it depends on the keyboard map: check it in VICE's keyboard settings or on its virtual
keyboard. `run/stop` opens the menu anyway.

## Files on disk

Texts are SEQ files on drive 8 (a 1541, an SD2IEC, a Pi1541, or VICE). They hold the text as it
is, in PETSCII, with a `return` at the end of each paragraph, so other programs can read them too.

- **`C=` + `S` saves.** The status line asks for the name, already filled in with the current one: type
  or change it (up to 16 characters; `, : * ? = "` are not allowed), then `return`. `run/stop`
  cancels. If a file with that name is there, it is replaced.
- **`C=` + `O` opens a text.** Same prompt. The text in memory is replaced only when the drive says the file is
  there; the cursor goes to the start. If the file is longer than the free memory, its first part
  is loaded and the status line says so.
- **`C=` + `D` shows the directory**, a page at a time: any key for the next page, `run/stop` to go back.
  At the end the status line shows the size of the text and the free bytes.
- **`C=` + `N` starts a new text.**

Open, new and quit ask `Y`/`N` first if the text has changes that are not saved.

After each operation the status line shows the result until the next key: `Saved 1234 bytes`,
`Loaded 1234 bytes`, or the drive's own message when something goes wrong, for example
`Disk: 62, file not found,00,00`. If no drive answers on 8: `Drive 8 is not answering`.

Saving goes at the speed of the KERNAL's serial routines, a few hundred bytes a second on a 1541:
a 10 KB letter takes about half a minute.

---

# 2. How it is built

## 2.1 Memory

```
$0801   BASIC line (10 SYS ...) and the program, about 5 KB
        variables (BSS) and the PETSCII -> screen code table
BUFBEG  the text, up to $CFFF: about 45 KB
$D000   I/O
$E000   KERNAL
```

At start the program switches the BASIC ROM off (`$01 = $36`), so the RAM at `$A000-$BFFF` can be
read and the text buffer runs in one piece from the end of the program to `$CFFF`. The KERNAL stays
on: its interrupt scans the keyboard and `GETIN` returns the keys, already decoded in PETSCII and
with auto repeat (`$028A = $80`). `run/stop` + `restore` still works: the KERNAL switches BASIC back
on before its warm start.

## 2.2 The gap buffer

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
  at a time, that also counts the `return`s). `f2` / `f8` on a full 45 KB buffer take 1.2 to 1.6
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

## 2.3 Lines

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

## 2.4 Scrolling

After a key, `refresh` makes sure the cursor is on the screen:

- if it is before the first line, that line becomes the line of the cursor;
- if it is just below the last line, the screen moves up by one line;
- if it is further down (`f8`), the line of the cursor goes to the middle of the screen.

An edit on the first row can change where that row starts (deleting at its start can pull a word
back into the line above): then the start is computed again from its paragraph. The same happens
after an edit *above* the first row, which is possible only when keys come faster than a redraw
(`f2`, a few letters and `f8` in a row): the text under `top_off` has moved.

## 2.5 The disk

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

## 2.6 The menu bar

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

## 2.7 Testing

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
  row described in 2.4.
- The menu bar in the same simulator: the tap on `C=` (bit 1 of `$028D` set, then cleared), `C=` +
  a key that is not a tap, run/stop, the moves in and between the menus, the items and all the
  shortcuts.

The serial bus itself is the KERNAL's job, so the last check is on the real machine.
