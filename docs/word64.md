# Word64 (Commodore 64): user manual

A word processor for the C64, built step by step. Step 1 is the text engine: typing, editing,
word wrap and scrolling. Step 2 is the disk: load and save, the directory. Step 3 is the menu
bar. Step 4 is blocks (copy, cut, paste) and search (find, replace). Step 5 is a file browser to
open a text, and a script to read and write Word64's texts on the Mac. Step 6 lets the graphic
characters of the keyboard be typed. Printing comes next.

Source: `apps/word64/word64.s`. Build with `make word64`, try it with `make word64-run`
(VICE) or copy `build/word64.prg` to the real machine and `RUN` it.

How it is built (memory, the gap buffer, the disk, the menus...) is in the developer manual,
[word64-dev.md](word64-dev.md).

The first row is the **status line**:

```
 letter-to-anna  * L12    C5  Free 42562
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
| `C=` + `B` | selection on (a block from here to the cursor) / off |
| `C=` + `C` / `X` / `V` | copy / cut the block, paste |
| `C=` + `A` | select all |
| `C=` + `F` / `G` | find, find the next one |
| `C=` + `R` | replace |
| `C=` (a tap), `run/stop` | the menu bar (`run/stop` while selecting: selection off) |
| `f3` | graphic characters on / off |

Every key repeats when held, `del` and the cursor keys included. When the buffer is full the
border flashes and the character is not inserted.

## The menu bar

A tap on the `C=` key (press and release it, with no other key) opens the menu bar in place of the
status line; `run/stop` opens it too. The first menu opens below its title:

```
 File  Edit  Search  Go
 New          C=N
 Open...      C=O
 Save...      C=S
 Directory    C=D
 Quit         C=Q
```

- left / right: another menu (File, Edit, Search, Go);
- up / down: an item;
- `return`: do it;
- `C=` again, or `run/stop`: close the menu.

**Edit** has the blocks (Mark block, Copy, Cut, Paste, Select all), **Search** has Find, Find
next and Replace. The **Go** menu has the moves: start and end of the text (`f2` / `f8`), page up and down (`f1` /
`f7`). `f3` turns the graphic characters on and off; `f4` to `f6` are free for later.

Every item shows its shortcut. `C=` + a letter is a command, like the Command key on a Mac; to type
the graphic characters that `C=` + a letter gives on the C64, press `f3` first (see *Graphic
characters*).

In VICE the `C=` key is usually the left `Ctrl` key of the computer (and the C64's `CTRL` is
`Tab`), but it depends on the keyboard map: check it in VICE's keyboard settings or on its virtual
keyboard. `run/stop` opens the menu anyway.

## Files on disk

Texts are SEQ files on drive 8 (a 1541, an SD2IEC, a Pi1541, or VICE). They hold the text as it
is, in PETSCII, with a `return` at the end of each paragraph, so other programs can read them too.

- **`C=` + `S` saves.** The status line asks for the name, already filled in with the current one: type
  or change it (up to 16 characters; `, : * ? = "` are not allowed), then `return`. `run/stop`
  cancels. If a file with that name is there, it is replaced.
- **`C=` + `O` opens a text.** It reads the disk's directory and lists the files that can hold a
  text, SEQ and PRG, with their size in blocks and their type:

  ```
   Open a text  RETURN open  RUN/STOP back
    (type a name)
   letter             3     seq
   test2              1     prg
  ```

  PRG too, because the Kung Fu Flash (and an SD2IEC) keeps a file on its SD card with no type,
  and lists it as PRG: that is how a text saved there comes back.

  Up and down choose (the list scrolls when it is longer than the screen), `return` opens,
  `run/stop` goes back to the text. The first item, `(type a name)`, asks for the name on the
  status line, as save does: for a file the list does not show. The text in memory is replaced
  only when the drive says the file is there; the cursor goes to the start. If the file is longer
  than the free memory, its first part is loaded and the status line says so.
- **`C=` + `D` shows the directory**, a page at a time: any key for the next page, `run/stop` to go back.
  At the end the status line shows the size of the text and the free bytes.
- **`C=` + `N` starts a new text.**

Open, new and quit ask `Y`/`N` first if the text has changes that are not saved.

After each operation the status line shows the result until the next key: `Saved 1234 bytes`,
`Loaded 1234 bytes`, or the drive's own message when something goes wrong, for example
`Disk: 62, file not found,00,00`. If no drive answers on 8: `Drive 8 is not answering`.

Saving goes at the speed of the KERNAL's serial routines, a few hundred bytes a second on a 1541:
a 10 KB letter takes about half a minute.

## Graphic characters

`C=` + a key gives Word64's commands, so to type the graphic characters drawn on the front of the
keys (on the left: lines, corners, blocks) press `f3` first. The status line turns green, and
until `f3` again:

- `C=` + a key types its graphic character;
- the menu bar does not open (neither with a tap on `C=` nor with `run/stop`) and the `C=`
  shortcuts do not work;
- letters, `return`, `del`, the cursor keys and `f1`, `f2`, `f7`, `f8` work as usual.

In all there are 37 graphic characters. With `f3` on there are 31: `C=` + a key, and `SHIFT` +
`£` / `@`:

| Key | | Code | Key | | Code |
|---|:-:|---|---|:-:|---|
| `C=` + `A` | ┌ | `$B0` | `C=` + `Q` | ├ | `$AB` |
| `C=` + `B` | ▚ | `$BF` | `C=` + `R` | ┬ | `$B2` |
| `C=` + `C` | ▝ | `$BC` | `C=` + `S` | ┐ | `$AE` |
| `C=` + `D` | ▗ | `$AC` | `C=` + `T` | ▔ | `$A3` |
| `C=` + `E` | ┴ | `$B1` | `C=` + `U` | 🮃 | `$B8` |
| `C=` + `F` | ▖ | `$BB` | `C=` + `V` | ▘ | `$BE` |
| `C=` + `G` | ▏ | `$A5` | `C=` + `W` | ┤ | `$B3` |
| `C=` + `H` | ▎ | `$B4` | `C=` + `X` | ┘ | `$BD` |
| `C=` + `I` | ▄ | `$A2` | `C=` + `Y` | 🮂 | `$B7` |
| `C=` + `J` | ▍ | `$B5` | `C=` + `Z` | └ | `$AD` |
| `C=` + `K` | ▌ | `$A1` | `C=` + `@` | ▁ | `$A4` |
| `C=` + `L` | 🮈 | `$B6` | `C=` + `+` | ▒ | `$A6` |
| `C=` + `M` | ▕ | `$A7` | `C=` + `£` | 🮏 | `$A8` |
| `C=` + `N` | 🮇 | `$AA` | `SHIFT` + `£` | 🮙 | `$A9` |
| `C=` + `O` | ▃ | `$B9` | `SHIFT` + `@` | ✓ | `$BA` |
| `C=` + `P` | ▂ | `$AF` | | | |

Six more can be typed always, also with `f3` off, because their keys are not commands:

| Key | | Code | Key | | Code |
|---|:-:|---|---|:-:|---|
| `SHIFT` + `*` | ─ | `$C0` | `C=` + `-` | 🮌 | `$DC` |
| `SHIFT` + `+` | ┼ | `$DB` | `C=` + `*` | 🮘 | `$DF` |
| `SHIFT` + `-` | │ | `$DD` | `SHIFT` + `↑` | 🮖 | `$DE` |

The table shows each character as Unicode draws it (the same characters the script for the Mac
uses); the C64's own drawing may differ by a pixel or two.

The other graphics of `SHIFT` + a letter do not exist in the lowercase / uppercase character set
Word64 uses: there `SHIFT` + a letter is a capital.

## Texts on the Mac

A text saved on a Kung Fu Flash or an SD2IEC is a file on its SD card, with the name given in
Word64 in capitals (`LETTER`) and no extension. It is plain text, but in PETSCII, the C64's
character set: opened as it is on the Mac, upper and lower case come out swapped and the capitals
as strange characters. `tools/word64/word64_text.py` converts it both ways:

| VS Code | Terminal | What it does |
|---|---|---|
| Tasks → *C64 · word64: a saved text to UTF-8…* | `make word64-txt FILE=/Volumes/KFF/LETTER` | writes `LETTER.txt` next to it, UTF-8, to open with any editor |
| Tasks → *C64 · word64: a text from the Mac to Word64…* | `make word64-seq FILE=letter.txt` | writes `LETTER` next to it, PETSCII, to copy onto the SD card |

From the Mac to the C64, what the C64 cannot show is replaced, and the script lists what it
replaced: letters with accents lose them (`è` becomes `e`), typographic quotes and dashes become
plain ones, `{ }` become `( )`. A text that goes C64 -> Mac -> C64 comes back the same.

The graphic characters become the Unicode characters made for them (`┌─┐`, `▚`, `🮙`...); the
less common ones are in its "Symbols for Legacy Computing" block, and need a recent font to be
seen on the Mac. They go back to the C64 as they were.

## Blocks

1. Put the cursor at one end of the block and press `C=` + `B` (Edit → Mark block). Word64 is now
   selecting, and the status line says so, with the way out:

   ```
    SELECT  C=C copy  C=X cut  RUN/STOP end
   ```

2. Move the cursor to the other end, with any move: arrows, `home`, `clr`, pages, `f2`, `f8`. The
   block is shown in reverse as it grows, forwards or backwards.
3. `C=` + `C` copies it, `C=` + `X` cuts it. Either ends the selection: the cursor is free again,
   to go where the text is wanted.

`C=` + `V` pastes what was copied or cut at the cursor, as many times as needed, selecting or not;
the cursor ends up after the pasted text. With an empty clipboard it does nothing but say so.
`C=` + `A` (Select all) starts a selection that holds the whole text.

The selection also ends with `C=` + `B` again, with `run/stop`, or with any change to the text. A
block can be copied or cut if it is no longer than 8000 bytes; the clipboard takes nothing from the
text's memory.

## Search and replace

- **`C=` + `F` finds.** The status line asks what (it remembers the last search); the search starts
  at the cursor and, at the end of the text, goes on from the start (the status line then says
  `Found, from the top`). What is found becomes the block, with the cursor at its start.
- **`C=` + `G` finds the next one.**
- **`C=` + `R` replaces.** It asks what to replace and what with (this one can be empty, to
  delete), then, from the cursor to the end of the text, shows each one and asks: `Y` replaces it,
  `N` skips it, `A` replaces it and all the others without asking, `run/stop` stops. At the end:
  `Replaced 3`.

Upper and lower case do not matter: `anna` finds `Anna` and `ANNA` too.
