# Word64 (Commodore 64)

A word processor for the C64, built step by step. Step 1 is the text engine: typing, editing,
word wrap and scrolling. Saving and loading, blocks, search and printing come next.

Source: `c64/word64/word64.s`. Build with `make word64`, try it with `make word64-run`
(VICE) or copy `build/word64.prg` to the real machine and `RUN` it.

1. [How to use the program](#1-how-to-use-the-program)
2. [How it is built](#2-how-it-is-built)

---

# 1. How to use the program

The first row is the **status line**: the line the cursor is on (counted in paragraphs, that is
lines ended by `return`), the column, and the bytes still free. The 24 rows below show the text.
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
| `run/stop` | quit, after a `Y` (the text is lost) |

Every key repeats when held, `del` and the cursor keys included. When the buffer is full the
border flashes and the character is not inserted.

---

# 2. How it is built

## 2.1 Memory

```
$0801   BASIC line (10 SYS ...) and the program, about 2.2 KB
        variables (BSS) and the PETSCII -> screen code table
BUFBEG  the text, up to $CFFF: about 48 KB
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

The price is paid elsewhere, in two places:

- A long jump moves the gap one character at a time, about 70 cycles per character to the right
  and 110 to the left (0.07-0.11 ms). `f2` / `f8` on a letter of 5 KB take about half a second; on
  a full 48 KB buffer, 3 to 5 seconds. Arrows, up and down, a page, cost nothing noticeable. (A
  faster copy loop for long jumps is a possible improvement.)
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
back into the line above): then the start is computed again from its paragraph.

## 2.5 Testing

The program was tested in VICE, driven through its remote monitor, against a model of the same rules
written in Python. After each group of keys the test compares the text, the cursor, the first line
on the screen, the 24 rows drawn and the cursor cell with the model.

- 1600 random keys on short texts (up to 15 lines): words of every length, words longer than a line,
  `return`, `del`, `inst`, cursor keys, `home`, `clr`, `f2`, `f8`.
- Three texts of about 3000 characters (110 lines), then 60 random moves each, page up and page down
  included: scrolling in both directions, jumps to the start and the end.

The test ran with the free Open ROMs of the MEGA65 in place of the Commodore ROMs, so the last check
is on the real machine.
