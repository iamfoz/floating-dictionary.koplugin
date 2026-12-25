# Tests inside a Real KOReader

Each scenario starts KOReader without a screen, opens a small test book, touches the page the way a reader does, and checks what KOReader shows.

## Running Them

You need desktop Linux, Python 3, `openssl` (for `update_secure`), and a build of KOReader for it: unpack the Linux archive of a release or a nightly build. The folder to name is the one with `reader.lua` in it.

```sh
python3 test/rig/run.py --koreader ~/koreader/lib/koreader                       # everything: a few minutes
python3 test/rig/run.py --koreader ~/koreader/lib/koreader card_actions -v       # one scenario, with its full report
python3 test/rig/run.py --koreader ~/koreader/lib/koreader --out /tmp/out my.lua # a file of yours; pictures and logs are kept
```

- `KOREADER_DIR` in the environment does the same as `--koreader`.
- `-j 8` sets how many run at the same time.
- `--plugin DIR` tests another copy of the plugin. A new scenario should fail with the version before your change.

Every run has a home folder of its own, with three dictionaries, two EPUB files and a PDF file from `assets.py`, and cannot reach the network. It fails if a check fails, if KOReader logs an error that the scenario does not expect, or if the scenario does not get to its end.

## Writing One

```lua
--@variants classic kindle
--@settings { ["floatingdictionary_popup_style"] = os.getenv("FD_VARIANT") }
-- What a reader should see, in a sentence or two.
return function(t)
    t:hold(t:word_box("river"))
    t:wait(0.5)
    t:eq(t:card_word(), "river", "the card is about the word")
    t:shot("card")
    t:tap_action("vocabulary")
    t:wait(0.3)
    t:check(t:saved_words().river, "the word is saved")
end
```

Put it into `scenarios/`. The lines at the top that begin with `--@` say how to start KOReader:

| Line | Meaning |
| --- | --- |
| `--@size 1072x1448 600x800` | The sizes of the screen, with a run for each. Without it, 1072x1448. |
| `--@variants a b` | A run for each word, which is in `t.variant`, and in `FD_VARIANT` for the settings. |
| `--@settings { ["key"] = value }` | KOReader's settings. There may be several such lines. |
| `--@book rig.pdf` | The book to open: `rig.epub` (without this line), `second.epub`, `rig.pdf`, or `none` for the file browser. |
| `--@dicts none` | No dictionaries. |
| `--@runs 2` | Starts KOReader again when the scenario has ended, with everything it saved. `t.run` counts the starts. |
| `--@expect pattern` | A regular expression for lines in KOReader's log that look like errors but belong to the scenario. |

The functions of `t` are explained in `driver.lua`. The ones you will need most:

- **Touching:** `t:tap`, `t:hold`, `t:hold_drag` and `t:swipe` take a box or a place on the screen, `t:key` the name of a key. `t:tap_text` and `t:tap_action` tap a text or a button of the card.
- **Finding:** `t:word_box` for a word in the book, `t:card_word_box` for one in the definition, `t:find_text` for any text in a window.
- **Looking:** `t:card()`, `t:card_word()`, `t:card_text()`, `t:saved_words()`, `t:n_windows()`, `t:top()`, and `t:shot(name)` for a picture.
- **Checking:** `t:check(condition, message)` and `t:eq(got, wanted, message)`.
- **Waiting:** `t:wait(seconds)` and `t:wait_for(function)`. KOReader goes on working in the meantime, so wait after every touch.

`t:word_box` asks KOReader what is at each place of the page, which takes marks such as those of a search away: find your words before that.
