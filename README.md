# Floating Dictionary

**Floating Dictionary** is a KOReader plugin that replaces the standard dictionary window with a compact floating card.

Select a word and a floating card appears with its definition, dictionary source, navigation controls, and configurable action buttons such as **Wikipedia**, **Translate**, **Highlight**, and **Save for review**.

The plugin also includes a configurable selection menu, per-book word review, dictionary result navigation, cascade lookups, and **FastDict**, an in-process StarDict lookup engine.

**Current version: 6.2.5**

---

## Table of Contents

1. [Features](#features)
2. [Requirements](#requirements)
3. [Installation](#installation)
4. [First Steps](#first-steps)
5. [Settings Reference](#settings-reference)
6. [Popup Styles](#popup-styles)
7. [Footer Buttons and Other Plugins](#footer-buttons-and-other-plugins)
8. [Small Selection Menu](#small-selection-menu)
9. [Word Review](#word-review)
10. [Fast Lookups (FastDict)](#fast-lookups-fastdict)
11. [Updating](#updating)
12. [Troubleshooting](#troubleshooting)
13. [Development](#development)
14. [Licence and Credits](#licence-and-credits)

What is new in each version is in [CHANGELOG.md](CHANGELOG.md).

---

## Features

- **Floating dictionary card** instead of the standard full-screen dictionary window.
- **Three popup styles:** Classic, Kobo, and Kindle.
- **Cascade lookups:** long-press a word inside a definition, or tap a link, to look it up on a new dictionary card. A breadcrumb trail lets you navigate back through the lookup chain.
- **Multiple dictionary results:** browse several results for the same word with a result counter such as `1/3`, previous/next arrows, and the page-turn buttons at the start or end of a definition.
- **Dictionary order:** choose which installed dictionary is searched first.
- **Configurable footer buttons:** Highlight, Wikipedia, Translate, Fulltext search, and Save for review.
  - Show or hide buttons.
  - Reorder buttons.
  - Rename button labels.
  - Assign custom icons.
- **Other plugin buttons:** integrate buttons provided by other dictionary plugins, such as X-Ray or AI assistant plugins.
- **Small selection menu:** display up to five configurable actions when selecting text.
- **Smart Highlight:** optionally turn any selection of two or more words into an instant highlight without opening the dictionary popup.
- **Word Review:** save words while reading and review them later on a per-book basis.
- **Vocabulary Builder integration:** optionally send saved words to KOReader's Vocabulary Builder plugin.
- **FastDict:** an in-process StarDict engine for faster lookups.
- **Appearance controls:** customise interface language, font, font size, card height, border appearance, popup position, highlight styles, and transition animations.
- **Built-in updater:** check GitHub Releases for new versions directly from KOReader.

---

## Requirements

- A device running **KOReader**, including Kobo, Kindle, Android, Linux, and other supported platforms.
- At least one **StarDict dictionary** installed in KOReader.
- An internet connection for **Wikipedia**, **Translate** and updates.
- **Vocabulary Builder** is optional and only required if you want saved words mirrored there.

---

## Installation

1. Download `floatingdictionary.koplugin.zip` from the latest release on the repository's **Releases** page.
2. Unzip the downloaded archive.
3. You should get a folder whose name ends in `.koplugin`.
4. Copy the `.koplugin` folder into the `plugins` directory of your KOReader installation.

Typical locations include:

- **Kobo:** `.adds/koreader/plugins/`
- **Kindle:** `koreader/plugins/`
- **Android:** the `plugins` folder inside your KOReader data directory

5. Restart KOReader.
6. Open a book.
7. Open the main menu and go to the settings section.
8. You should see **Floating Dictionary** in the KOReader menu.

Version 6.2.4 and older look for updates in the repository of the original author, so replace them by hand once. Your settings and saved words are kept. If you have added icons of your own, copy them first: see [Manual Update](#manual-update).

---

## First Steps

After installation:

1. Open a book and long-press a word.
2. The Floating Dictionary card should appear.
3. Open the KOReader menu and select **Floating Dictionary**.
4. Make sure **Enable Floating Dictionary** is turned on.
5. Go to **Appearance > Popup style** and choose between:
   - Classic
   - Kobo
   - Kindle
6. Go to **Context menu > Buttons shown in preview** to choose which text buttons appear in the dictionary card.
7. If you want buttons provided by other plugins, configure them under **Context menu > Other plugins**.

---

## Settings Reference

The plugin adds a **Floating Dictionary** entry to the KOReader menu.

### Enable Floating Dictionary

Turns the floating dictionary card on or off.

### Check for Updates

Checks GitHub Releases for a newer version of Floating Dictionary and installs it when available.

### About

Shows the farewell of DisastrousPatience83, who created the plugin, its version and build, and where updates come from.

---

### Appearance

#### Language

Sets the interface language used by the plugin: English, Spanish, Portuguese or Brazilian Portuguese.

#### Preview Font

Overrides the font family used inside the floating dictionary card.

#### Popup Style

Choose between:

- **Classic**
- **Kobo**
- **Kindle**

#### Popup Position

Controls where the dictionary card appears.

- **Near word:** the card is positioned close to the selected word.
- **Screen edge:** the card is docked to the top or bottom edge of the screen.

The **Kindle** style always uses **Screen edge** positioning.

#### Card Height

Sets the maximum height of the dictionary card as a percentage of the screen. Up to 50 %, the card leaves the selected word visible, unless the text is very large and the screen is held sideways.

#### Popup Font Size

Controls the font size used inside the dictionary card.

#### Popup Border

Adjusts the border thickness and darkness.

#### Highlight Styles

Controls the appearance of highlights created through the plugin.

#### Card Transition Animations

Enables or disables popup transition animations. Only on devices that can show them.

---

### Dictionary

#### Dictionary Order

Controls the order in which installed dictionaries are searched.

Tap a dictionary to select it, then use:

- **Move up**
- **Move down**

The dictionary at the top of the list is given priority.

#### Fast Lookups (FastDict)

Turns the FastDict lookup engine on or off. See [Fast Lookups (FastDict)](#fast-lookups-fastdict).

---

### Context Menu

#### Buttons Shown in Preview

Controls the text buttons displayed in the dictionary card.

You can:

- Show or hide buttons.
- Reorder buttons.
- Rename button labels.
- Assign custom icons.

The previous/next arrows are in the list, too. Buttons supplied by other plugins are managed separately.

#### Enable Small Menu

Turns the small selection menu on or off.

#### Small Menu Buttons

Choose up to five buttons and configure their order.

#### Other Plugins

Manages buttons supplied by other dictionary plugins.

You can control their visibility, position, text, and icons.

#### Smart Highlight

Turns any selection of two or more words into an instant highlight without opening the dictionary popup.

Smart Highlight is **off by default**.

Single-word selections are not affected.

---

### Word Review

Contains the settings for the Word Review feature: where words saved with **Save for review** are stored, when the review card appears, and which words it shows.

---

## Popup Styles

Floating Dictionary provides three popup styles. All styles use the same dictionary data and provide the same core functionality. Only the presentation changes.

### Classic

The default style.

A floating card with rounded corners and a footer row of buttons stretched across the available width.

### Kobo

A layout inspired by Kobo's dictionary presentation.

The card displays:

1. The selected word.
2. The definition.
3. The dictionary name.

Footer buttons are compact and grouped toward the left.

When multiple dictionary results are available, the result counter is displayed next to the word.

### Kindle

A full-width dictionary panel docked to the screen edge.

It uses square corners and a single line along its top edge.

The Kindle style has the following layout:

- The **headword** is displayed in bold.
- The **phonetic pronunciation** appears on the same line when provided by the dictionary.
- The **definition body** is displayed in italics.
- The **dictionary source** appears at the bottom of the card, below a thin separator line.
- Configured buttons appear as a row of tabs next to **Dictionary**, following the order configured by the user.
- Hidden buttons are not displayed.
- If the tab labels do not fit, spacing is reduced first, and then the font size. Only when even that is not enough do the longest labels lose their ends.
- Only the previous/next navigation arrows remain in the footer.

The Kindle style always uses **Screen edge** positioning regardless of the saved **Popup position** setting.

When switching back to Classic or Kobo, the previously configured popup position is restored.

---

## Footer Buttons and Other Plugins

### Text Buttons

Open:

**Floating Dictionary > Context menu > Buttons shown in preview**

From there you can:

- Show or hide individual buttons.
- Move buttons up or down.
- Set a custom **Button Text**.
- Leave Button Text empty to restore the default single-letter label.
- Choose a custom icon from those in the folder `floatingdictionary-images` of the plugin, where you can add your own `.svg` files. An icon that is named after its button, in a folder `icons` beside it, is used without being chosen: `highlight`, `wikipedia`, `vocabulary` or `translate`, with `.svg` or `.png` at the end.

The previous/next navigation arrows are in the list, too. Buttons supplied by other plugins are managed elsewhere.

### Buttons from Other Plugins

Open:

**Floating Dictionary > Context menu > Other plugins**

Use **Show buttons from other plugins** as the master switch.

All detected buttons supplied by other plugins are listed with their current position on the card and visibility state. **Move up** and **Move down** also take them past the card's own buttons.

Select a plugin button and configure:

- **Move up**
- **Move down**
- **Hide**
- **Show**
- **Button text**
- **Button icon**

When you activate one of these buttons:

1. The Floating Dictionary card closes.
2. The selected plugin performs its own action.
3. The highlight of the original word is cleared when the other plugin's window closes.

### Wikipedia and Translate

Wikipedia and Translate require an internet connection.

If Wi-Fi is disabled, KOReader asks whether you want to connect.

If you decline the connection request, the dictionary card remains open.

---

## Small Selection Menu

The Small Selection Menu appears when you select text.

By default, it provides actions such as:

- Highlight
- Note
- Save

It also comes up for a word that you type, or pick in a footnote or an article. Nothing is selected in the book then, so Highlight and Note are grey.

### Enabling the Menu

Go to:

**Floating Dictionary > Context menu > Enable small menu**

### Choosing Buttons

Go to:

**Floating Dictionary > Context menu > Small menu buttons**

You can select up to **five buttons**.

Available buttons include:

- Text buttons configured under **Buttons shown in preview**
- Add Note
- Buttons supplied by other plugins

Buttons supplied by other plugins can have their own **Button Text** for the Small Selection Menu. This text is configured separately from the button text used in the dictionary card.

The menu never displays more than five buttons.

If five buttons are already enabled, you must remove one before adding another.

---

## Word Review

Word Review allows you to save words while reading and review them later.

### Saving a Word

Use **Save for review** from:

- The Floating Dictionary card.
- The Small Selection Menu.

### Storage

The destination can be configured as:

- **Word Review**
- **Vocabulary Builder**
- **Both**

The default is **Both**.

### Per-Book Review

Saved words are associated with the book in which they were saved.

The review card can also appear when you open a book or wake the device. It shows a word that you have saved in this book and not mastered yet or, if there is none, a random word from your dictionaries. Under **Word Review** you can switch both occasions off, or choose where the words come from.

Word Review is additionally available from the KOReader file browser, where you can manage your saved words.

### Where the Words Are Kept

In one file, `floatingdictionary_words.lua` in KOReader's `settings` folder, with a second copy beside it that ends in `.old`. Words stay with their book when it is renamed or moved, and outlive it when it is deleted. To take them to another device, copy this file too: neither the books nor KOReader's metadata folders contain them.

Versions up to 6.2.4 had a file for every book. These are read once and left as they are. If you go back to such a version, it shows the words you had saved before the upgrade, but none saved after it.

---

## Fast Lookups (FastDict)

KOReader starts another program, sdcv, for every lookup. **FastDict** reads StarDict dictionaries inside KOReader instead, and finds the same entries, also for other forms of a word. See [fastdict](https://github.com/asxelot/fastdict.koplugin) for more information.

Enable or disable it under:

**Floating Dictionary > Dictionary > Fast lookups (FastDict)**

sdcv is still used for:

- Words that are only spelt alike, when nothing else is found.
- Special query syntax.
- Dictionaries that FastDict cannot read.
- Lookups that stop FastDict with an error.

For each dictionary, FastDict makes an index file (`.fdx`) beside it, or in KOReader's cache folder if it may not write there. That happens at the first lookup, or beforehand with **Build index caches now**.

---

## Updating

### Automatic Update

Open:

**Floating Dictionary > Check for updates**

The plugin checks GitHub Releases for a newer version, shows what is new, and installs it if you want. The download is checked and unpacked beside the installed version, which it only replaces as a whole. If anything goes wrong, nothing changes. Your own icons are kept.

This needs KOReader v2025.10 or newer.

### Manual Update

You can also update manually:

1. Download the new release.
2. Unzip it.
3. If you have added icons of your own to the folders `floatingdictionary-images` or `icons`, copy them.
4. Replace the existing `.koplugin` folder with the new version, and put your icons back.
5. Restart KOReader.

---

## Troubleshooting

### My Custom Button Text Is Cut Off

Update to the newest version of Floating Dictionary.

Earlier versions imposed an approximately 80-pixel limit on custom button labels.

Version 6.2.0 removes this limitation and allows the interface to adjust the available space more appropriately.

---

### Wikipedia or Translate Does Nothing

Check that your device is connected to the internet.

For Translate, also check KOReader's own translator settings.

---

### The Small Selection Menu Does Not Appear

Make sure:

**Context menu > Enable small menu**

is enabled.

In versions before 6.2.0, the Small Selection Menu could not find its own buttons. If you are using one of them, update to the newest version.

---

### Display Mode, Select Mode, or Extend Last Highlight Are Missing

These options were removed in version **6.2.0**.

See [CHANGELOG.md](CHANGELOG.md).

---

## Development

- **Unit tests** for the parts that work without KOReader:
  `python3 test/make_fixture.py /tmp/fixture`, then `luajit run_tests.lua /tmp/fixture`
- **Tests inside a real KOReader:** see [test/rig/README.md](test/rig/README.md).
- **Translations** are in `l10n/*.po`, with the English text as the key.

### Making a Release

1. Set the version in `_meta.lua` and at the top of this file. In `CHANGELOG.md`, put what is under **Unreleased** under the new version and the date, and add its link at the end of the file. Commit.
2. Run `tools/build_release.sh`. It packs the last commit into `floatingdictionary.koplugin.zip`.
3. Make a release on GitHub whose tag is the version, such as `v6.2.5`, and attach the zip file. Copy the new part of `CHANGELOG.md` into its description: readers see it before they install the update.

An update leaves every icon alone that is already there. If you redraw one in `floatingdictionary-images`, give the file a new name.

---

## Licence and Credits

Floating Dictionary is free software under the [GNU Affero General Public License, version 3](LICENSE), like KOReader itself. You may use, study, change and share it. Whoever passes on a changed version passes on the same freedom, with the source code.

Copyright © 2026 DisastrousPatience83 and the contributors.

- **DisastrousPatience83** created the plugin and wrote it up to version 6.2.4 ([their commits](https://github.com/iamfoz/floating-dictionary.koplugin/commits?author=DisastrousPatience83)).
- **[FastDict](https://github.com/asxelot/fastdict.koplugin)** by asxelot is the engine for fast lookups: `dictzip.lua`, `engine.lua`, `stardict.lua`, `parity_dump.lua` and their tests, and the part of `main.lua` that connects them with KOReader. It is under the [GNU General Public License, version 3](LICENSES/GPL-3.0.txt), and so are these parts, with the changes made to them here.
- The highlight styles began as an adaptation of the patch **[KoreaderHighlights](https://github.com/witnesscloser/KoreaderHighlights)** by witnesscloser. That patch was published without a licence (as of December 2026), so the licence above does not cover what is left of it in `highlightstyles.lua`.
