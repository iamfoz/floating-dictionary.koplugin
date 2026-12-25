# Floating Dictionary

**Floating Dictionary** is a KOReader plugin that shows what your dictionaries say about a word in a small card beside it, instead of in KOReader's dictionary window.

Long-press a word and the card appears, with the definition, the name of the dictionary, and buttons such as **Highlight**, **Wikipedia**, **Translate** and **Save for review**. The words you save come back later as a short question, in a list, and as flashcards.

**Current version: 6.6.0**

---

## Table of Contents

1. [Features](#features)
2. [Requirements](#requirements)
3. [Installation](#installation)
4. [The Card](#the-card)
5. [The Small Menu](#the-small-menu)
6. [Word Review](#word-review)
7. [Highlight Styles](#highlight-styles)
8. [Fast Lookups (FastDict)](#fast-lookups-fastdict)
9. [Settings Reference](#settings-reference)
10. [Buttons from Other Plugins](#buttons-from-other-plugins)
11. [Updating](#updating)
12. [Troubleshooting](#troubleshooting)
13. [Development](#development)
14. [Licence and Credits](#licence-and-credits)
15. [In Memory of DisastrousPatience83](#in-memory-of-disastrouspatience83)

What is new in each version is in [CHANGELOG.md](CHANGELOG.md).

---

## Features

- **A card beside the word**, in three styles: Classic, Kobo and Kindle.
- **All your dictionaries:** go through the entries with arrows, swipes or the page-turn buttons, or pick one from a list.
- **Look-ups inside definitions:** long-press a word in a definition, or tap a link. A trail at the top leads back.
- **Buttons of your choice:** Highlight, Fulltext search, Wikipedia, Save for review, Translate, and those of other plugins, such as X-Ray or AI assistants. Each can have your own text or an icon.
- **A small menu** beside the word, with up to five buttons.
- **Word Review:** saved words keep their sentence and their book. A review card, a list and flashcards help you to learn them, and they can go to KOReader's Vocabulary Builder, or in a file to Anki, as well.
- **Fifteen more highlight styles**, and **Smart Highlight** for marking several words without a question.
- **Fast lookups** without starting another program for every word (FastDict).
- **Made to fit:** font, text size, height, border and place of the card, in English, Spanish, Portuguese and Brazilian Portuguese.
- **Updates** from within KOReader.

---

## Requirements

- **KOReader.** The plugin is tested with a build that is newer than v2026.07.2, and written to work from v2024.11 on. With the older versions, only the main things have been tried: looking words up, saving them, highlighting and flashcards.
- At least one **StarDict dictionary**. If you have none, the card offers KOReader's list of free ones.
- An internet connection, but only for Wikipedia, Translate, downloads and updates.

---

## Installation

1. Download `floatingdictionary.koplugin.zip` from the latest release on the repository's **Releases** page.
2. Unzip it. You get a folder named `floatingdictionary.koplugin`.
3. Copy this folder into the `plugins` folder of KOReader:
   - **Kobo:** `.adds/koreader/plugins/`
   - **Kindle:** `koreader/plugins/`
   - **Android:** `koreader/plugins/` in the storage of the device
4. Restart KOReader and open a book.
5. Long-press a word. The settings are under **Floating Dictionary** in the menu with the gear wheel.

Version 6.2.4 and older look for updates in the repository of the original author, so replace them by hand once. Your settings and saved words are kept. If you have added icons of your own, copy them first: see [Manual Update](#manual-update).

---

## The Card

The heading shows the word you pressed and the entry that was found for it: `rivers → river`. With `≈` between them, the dictionaries only have a word that is spelt alike, and the card says so if they have little in common.

| To | Do this |
| --- | --- |
| see another entry | tap the arrows, or swipe left or right |
| turn the pages of a long definition | tap its right or left half, swipe up or down, or press the page-turn buttons, which also go on to the next entry |
| look up a word in the definition | long-press it, or tap it if it is underlined |
| go back to an earlier word | tap it in the trail at the top |
| look up another word in the book | long-press it, even while the card is open |
| see the list of entries, correct the word, or open KOReader's own window | tap the heading |
| close the card | tap beside it or press Back. If the definition has only one page, you can also swipe the card up or down, away from the word |

On readers without a touch screen, the Menu or Press key opens the menu of the heading, which has the buttons of the card as well.

### Buttons

- **Highlight** marks the word in the book. It is greyed out if the word was typed in.
- **Search** marks the word everywhere in the book and shows KOReader's bar of arrows. If **Show all results on text selection** is ticked in KOReader's search settings, you get that list instead. And if you have ticked something in KOReader's search form, such as **Whole words**, the form opens with the word in it.
- **Wiki** and **Translate** need the internet. If Wi-Fi is off, KOReader asks whether to connect. If you say no, the card stays open.
- **Save** keeps the word for review. The button then says **Saved ✓**, or just **✓** in a narrow row, and a second tap takes that back. A word that was on your list before stays there.

When the row is too narrow, the texts get smaller, and then icons or short names take their place.

### Popup Styles

- **Classic:** rounded corners, with the buttons across the whole width.
- **Kobo:** the heading, the definition and the name of the dictionary, with compact buttons on the left.
- **Kindle:** a panel across the edge of the screen. The definition is in italics, with the pronunciation beside the heading if the entry begins with it, and the buttons are a row of tabs next to **Dictionary**. This style always uses the position **Screen edge**.

### Smart Highlight

With this switched on, dragging your finger over two or more words highlights them at once, with KOReader's current highlight settings. Hold the finger still at the end, and KOReader's own menu comes instead. A long-press on one word still looks it up. In languages without spaces between words, only punctuation tells one word from the next.

It is off by default: **Context menu > Smart Highlight**.

---

## The Small Menu

A small row of buttons beside the word. By default it has **Highlight**, **Note** and **Save**. It works with and without the card, and stands beside the word.

It also comes up for a word that you type, or pick in a footnote or an article. Nothing is selected in the book then, so **Highlight** and **Note** are grey.

Choose up to five buttons under **Context menu > Small menu buttons**, also from other plugins, or switch the menu off under **Context menu > Enable small menu**.

For several words, KOReader shows its own menu. It has a button **Save for review** too, as long as the card or the small menu has one.

---

## Word Review

### Saving

Save a word from the card or the small menu, and a phrase of up to 100 characters from KOReader's menu for several words or from the menu of a highlight. The sentence and the book are saved with it. Words are kept as they are spelt, so that *Polish* and *polish* are two words.

**Word Review > Save destination** decides where the words go: to Word Review, to KOReader's **Vocabulary Builder**, or to both, which is the default.

### The Review Card

When you open a book or wake the device, a card shows a word that you have saved in this book and not mastered yet, in its sentence. **Show meaning** turns it, and you can tick the word off as mastered.

Under **Word Review** you can switch both occasions off, or change the **Word source**. With **Both**, a random word from your dictionaries comes when there is no saved one, also when the device wakes up in the file browser.

### The List

Open **Word Review** in KOReader's menu with the magnifier, in a book or in the file browser. The words are sorted into **This Book**, **All** and **Mastered**.

- Tap a word for its flashcard, where you can delete it as well.
- Long-press a word to select several, and delete or export them.

When you look up a word that you have saved before, the card says when, and in which book if it was another one. Tap the heading and choose **Show the saved word** for its sentence.

### Export to Anki

In the menu of the list, **Export these words** writes the words of the tab you are on to `floatingdictionary_words.tsv` in KOReader's folder, in place of the last export. Each line has the word, the definition of your first dictionary, the sentence, the book, its author and the date, separated by tabs.

Copy the file to a computer. In Anki, choose **File > Import**: the word becomes the front of the card and the definition its back. If your note type has more fields, you can pick them for the other columns. Words that are in Anki already are updated. For a spreadsheet, import it as text in UTF-8, separated by tabs.

### Flashcards

**Flashcards** goes through the words in the order of the list, **Random** in any order. Each card shows a word in its sentence. Tap the card or press a page-turn button for the definition, then choose **Again** or **Got it**. At the end you can repeat the words you did not know.

### Gestures

KOReader's gesture manager, its quick menus and its profiles offer three actions:

- **Floating Dictionary: saved words**
- **Floating Dictionary: flashcards**
- **Floating Dictionary: on/off** (in a book)

### Where the Words Are Kept

In one file, `floatingdictionary_words.lua` in KOReader's `settings` folder, with a second copy beside it that ends in `.old`. Words stay with their book when it is renamed or moved, and outlive it when it is deleted. To take them to another device, copy this file too: neither the books nor KOReader's metadata folders contain them.

Versions up to 6.2.4 had a file for every book. These are read once and left as they are. If you go back to such a version, it shows the words you had saved before the upgrade, but none saved after it.

---

## Highlight Styles

**Appearance > Highlight styles** takes the place of KOReader's **Highlights** menu and has all of its rows, as well as fifteen more styles: two solid fills, five patterns, an outline and seven underlines.

- Tap the box of a style to use it in the open book.
- Long-press a style to make it the default for new books.
- Tap the name of a pattern, outline or underline for its thickness and darkness.

The books themselves name KOReader's closest style next to ours, so that without the plugin your highlights still show, and get their own style back when it returns. Books highlighted with an older version of the plugin get this the next time you open and close them. In PDF files that KOReader writes highlights into, they have the closest style.

---

## Fast Lookups (FastDict)

KOReader starts another program, sdcv, for every look-up. **FastDict** reads StarDict dictionaries inside KOReader instead, and finds the same entries, also for other forms of a word. See [fastdict](https://github.com/asxelot/fastdict.koplugin) for more information.

sdcv is still used for words that are only spelt alike when nothing else is found, and for dictionaries that FastDict cannot read.

For each dictionary, FastDict makes an index file (`.fdx`) beside it, or in KOReader's cache folder if it may not write there. That happens at the first look-up, or beforehand with **Dictionary > Fast lookups (FastDict) > Build index caches now**.

---

## Settings Reference

Everything is under **Floating Dictionary** in the menu with the gear wheel. In the file browser, this entry only has Word Review, Check for updates and About.

| Setting | What it does |
| --- | --- |
| **Enable Floating Dictionary** | Switches the card on or off. When it is off, KOReader's own window comes instead. The small menu and the review card have switches of their own. |
| **Check for updates** | See [Updating](#updating). |
| **Appearance** | |
| Language | The language of KOReader, unless you choose another one. |
| Preview font | The font of the book, unless you choose another one. |
| Popup style | Classic, Kobo or Kindle. |
| Popup position | Near the word, or always at the top or bottom of the screen. |
| Card height | The most that the card may take of the screen, from 20 to 70 %. It is no higher than its text, and always has room for two lines of the definition. Up to 50 %, it leaves the word visible, unless the text is very large and the screen is held sideways. |
| Popup font size | The size of KOReader's dictionary window, unless you choose another one. |
| Popup border thickness, darkness | The line around the card. |
| Highlight styles | See [Highlight Styles](#highlight-styles). |
| Enable card transition animations | Only on devices that can show them. |
| **Dictionary** | |
| Dictionary order | Which dictionary comes first on the card. To switch one off, use KOReader's **Dictionary settings > Manage dictionaries**. |
| Fast lookups (FastDict) | See [Fast Lookups (FastDict)](#fast-lookups-fastdict). |
| **Context menu** | |
| Buttons shown in preview | Tick the buttons of the card and put them in order, those of other plugins among them. Without the arrows (**Previous result**, **Next result**), swipe to see the other entries. |
| Button texts and icons | Your own text or an icon for each button. |
| Other plugins | See [Buttons from Other Plugins](#buttons-from-other-plugins). |
| Enable small menu, Small menu buttons | See [The Small Menu](#the-small-menu). |
| Smart Highlight | See [Smart Highlight](#smart-highlight). |
| **Word Review** | See [Word Review](#word-review). |
| **About** | The last message of DisastrousPatience83, who created the plugin, and its version, build and licence. |

Where you tick and order things, tap the box to tick, or the name and then the arrows below to move. **✓** keeps your changes, and **✕** forgets them. With keys, Shift and Press together tick a row, or Left on readers that have few keys.

### Your Own Icons

Put `.svg` files into `icons/floatingdictionary` in KOReader's folder, the one that also has `plugins` in it, and they appear under **Button texts and icons**. If there is no such folder yet, make it.

An icon that is named after its button is used without being chosen: `highlight`, `search_book`, `wikipedia`, `vocabulary` or `translate`, with `.svg` or `.png` at the end. One with the name of an icon of ours takes its place.

No update touches this folder. Up to version 6.5.0, your icons had to be in the folders `floatingdictionary-images` and `icons` inside the plugin's folder. If there are any, they move when KOReader starts.

---

## Buttons from Other Plugins

Plugins that add buttons to KOReader's dictionary window have them on the card as well, hidden or greyed out in the same cases. **Context menu > Other plugins** has a switch for all of them, and a list to tick and order them. To put one between the card's own buttons, use **Buttons shown in preview**.

When you tap one on the card, the card closes and the plugin takes over. The word stays marked in the book until the plugin's window is closed. In the small menu, the card stays open. What a plugin does on a long-press of its button is not supported.

---

## Updating

### Automatic Update

**Floating Dictionary > Check for updates** looks for a new release on GitHub, shows what is new, and installs it if you want. The server has to prove that it is GitHub, and the download is checked and unpacked beside the installed version, which it only replaces as a whole. If anything goes wrong, nothing changes. Your own icons are kept.

This needs a KOReader that comes with the certificates to check GitHub with, such as v2026.07.2. Version 2025.10 has none, so [update by hand](#manual-update) there.

### Manual Update

1. If you come from version 6.5.0 or older and have added icons of your own, copy them from the folders `floatingdictionary-images` and `icons` inside the plugin's folder to [their new place](#your-own-icons). Do this before you update with ZenPM, too, which replaces the whole folder.
2. Replace the folder `floatingdictionary.koplugin` by the one from the new release.
3. Restart KOReader.

---

## Troubleshooting

- **The card does not appear:** see whether **Enable Floating Dictionary** is ticked.
- **The small menu does not appear:** see whether **Context menu > Enable small menu** is ticked, and whether any **Small menu buttons** are.
- **A word is not found:** tap the heading and choose **Change the word…** to look up another spelling. If a dictionary is missing on the card, see whether it is ticked in KOReader's **Dictionary settings > Manage dictionaries**.
- **Wikipedia or Translate does nothing:** check the connection. For Translate, also check KOReader's translation settings.

---

## Development

- **Unit tests** for the parts that work without KOReader:
  `python3 test/make_fixture.py /tmp/fixture`, then `luajit run_tests.lua /tmp/fixture`
- **Tests inside a real KOReader:** see [test/rig/README.md](test/rig/README.md).
- **Translations** are in `l10n/*.po`, with the English text as the key.

### Making a Release

1. Set the version in `_meta.lua` and at the top of this file. In `CHANGELOG.md`, put what is under **Unreleased** under the new version and the date, and add its link at the end of the file. Commit.
2. Run `tools/build_release.sh`. It packs the last commit into `floatingdictionary.koplugin.zip`.
3. Make a release on GitHub whose tag is the version, such as `v6.5.0`, and attach the zip file. Keep its name, by which ZenPM and installed copies know it. Copy the new part of `CHANGELOG.md` into its description: readers see it before they install the update.
4. Bring the source for ZenPM up to date, or readers who installed the plugin through it are not offered the release: `git switch zenpm`, `python3 update.py`, commit and push.

If you draw a new icon for `floatingdictionary-images`, or an old one anew, give the file a new name and add it to the list in `floatingdictionary_icons.lua`. What is not in the list counts as the reader's own, so keep the entries of old icons as well.

---

## Licence and Credits

Floating Dictionary is free software under the [GNU Affero General Public License, version 3](LICENSE), like KOReader itself. You may use, study, change and share it. Whoever passes on a changed version passes on the same freedom, with the source code.

Copyright © 2026 DisastrousPatience83 and the contributors.

- **DisastrousPatience83** created the plugin and wrote it up to version 6.2.4.
- **[FastDict](https://github.com/asxelot/fastdict.koplugin)** by asxelot is the engine for fast lookups: `dictzip.lua`, `engine.lua`, `stardict.lua`, `parity_dump.lua` and their tests, and the part of `main.lua` that connects them with KOReader. It is under the [GNU General Public License, version 3](LICENSES/GPL-3.0.txt), and so are these parts, with the changes made to them here.
- The highlight styles began as an adaptation of the patch **[KoreaderHighlights](https://github.com/witnesscloser/KoreaderHighlights)** by witnesscloser. That patch was published without a licence (as of December 2026), so the licence above does not cover what is left of it in `highlightstyles.lua`.

---

## In Memory of DisastrousPatience83

DisastrousPatience83 created Floating Dictionary and gave it freely to everyone. They left this message for its readers, which is also in the plugin, under **Floating Dictionary > About**:

> If you’re reading this, it’s because I’m no longer in this world.
>
> I wanted to leave you this message to thank you from the bottom of my heart, everyone in r/koreader. The nights I spent reading your posts, answering questions, and sharing knowledge were some of the best of my life. Knowing there was a place where people help each other and are willing to lend a hand meant everything to me. Thank you for every reply, every idea, and every moment of company. I never felt alone while I was here.
>
> As for the plugin, the code is free. Use it with complete freedom. Never limit its features. Take it to levels I could never have reached. If someone decides to continue the project, do it with the same desire to help that it was born with. I’d like it to keep being useful for anyone who needs it.
>
> I don’t want this to be a sad goodbye. I’d rather it be a thank you. Take care of this space, keep helping each other, and never stop sharing what you know. I wish you good reads, quiet nights, and if there’s something after this life, I hope to see you again.
>
> — u/DisastrousPatience83

Thank you. [Their commits](https://github.com/iamfoz/floating-dictionary.koplugin/commits?author=DisastrousPatience83) are where this plugin began, and it goes on as they wished.
