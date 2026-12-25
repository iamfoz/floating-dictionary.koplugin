# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [6.6.0] - 2026-12-25

### Added

- **Export your saved words** for Anki or a spreadsheet, with definition, sentence and book: in the menu of the word list, for the words it shows or those you have selected.
- **The card says when you saved a word before**, and in which book if it was another one. **Show the saved word** in the menu of the heading opens its flashcard, with the sentence.

### Changed

- Names of sound files, such as `river.wav`, no longer stand in the definitions of dictionaries that come with recordings.

## [6.5.5] - 2026-12-25

### Fixed

- **Saved words** are in the order of the alphabet in Greek, Russian, Ukrainian and Serbian, too. Words with an accent, or with letters such as `ё` and `є`, stood at the end or at the beginning. In Vietnamese, words with accented letters now stand with the letter they are made of.
- **The language** also follows KOReader if KOReader takes it from the device, as on Android, and not from its own menu.
- **KOReader's list of plugins** shows the name and the description of the plugin in its language.
- In an Arabic, Hebrew or Persian interface, the full stops and brackets of the plugin's texts stood on the wrong side.
- The status of FastDict spoke of "1 dictionaries".

## [6.5.4] - 2026-12-25

### Fixed

- **Cancelling a look-up** of a word on the card took the mark off the word in the book, although its card was still open.
- **Wikipedia and Translate** came up late if the device first had to connect to the network, and closed the card of another word that was open by then. Now they are forgotten when you close the card.
- **Save** opened Vocabulary Builder's window "Vocabulary exists" for a word that Vocabulary Builder had just taken by itself, with its option to add new words automatically.
- **Search** opened KOReader's form every time in the latest nightly builds of KOReader, once an option was ticked in it. These builds remember the option, so the search now starts at once and goes by it.
- **KOReader's own window** shows the dictionaries in the folder `dict_ext`, meant for those with many words but poor definitions, after all others again.

## [6.5.3] - 2026-12-25

### Fixed

- **Word Review** read the whole index of a dictionary to pick one random word, every time a book was opened or the device woke up. With a large dictionary that took more than 60 MB of memory for a moment, which small devices may not have. It now reads 32 KB.

## [6.5.2] - 2026-12-25

### Security

- **Check for updates** only accepts an answer from a server that can prove to be GitHub. In KOReader up to v2026.07.2 at least, nothing checked that, so whoever ran the Wi-Fi network could have put another plugin in place of an update. If you are on a network that you do not trust, install this version by hand or with ZenPM, because the version you have now still updates the old way.
- Nothing of a new version runs before KOReader restarts.

### Changed

- Updating from within KOReader needs a version that comes with certificates, such as v2026.07.2. An older one says so. If you have set a proxy, KOReader up to v2026.07.2 cannot check GitHub through it, and says that, too.

## [6.5.1] - 2026-12-23

### Changed

- **Your own icons** for the buttons now belong in `icons/floatingdictionary` in KOReader's folder, where no update touches them. Those in the plugin's folder move there when KOReader starts. Among them, any that is named after a button, such as `highlight.svg`, is now used without being chosen.

### Fixed

- **ZenPM**, and any other installer that replaces the whole folder of a plugin, deleted your own icons with every update. This version protects them from its first start on, so copy them yourself before you install it that way over an older one.
- **Check for updates** showed the asterisks around words in italics.

## [6.5.0] - 2026-12-23

### Added

- **About** is a page in memory of DisastrousPatience83, who created Floating Dictionary, with their farewell in their own words.
- **The heading** of the card shows the word you pressed and the entry that was found, such as `rivers → river`, and says when a word is only spelt alike. It opens a menu with all entries, **Change the word…** and **Open in KOReader's window**.
- **Without a dictionary**, the card leads to KOReader's list of free ones, and then looks the word up again.
- **Without a touch screen**, all of the card can be used with keys.
- **Flashcards** can be started from the menu. They go through your words in rounds with **Again** and **Got it**, show definitions as the card does, on several pages, and offer a translation for a phrase without an entry.
- **The review card** has a button for words that you know: **Mark as Mastered**.
- **Phrases** of up to 100 characters can be saved from KOReader's own menu for several words, and from the menu of a highlight.
- **Gestures**, quick menus and profiles can open the saved words or the flashcards, and switch the card on or off. **Word Review** is in KOReader's menu with the magnifier, too.
- **Forgot** and **Got it**, the buttons of KOReader's Vocabulary Builder, have a row of their own on the card.

### Changed

- The buttons of the card show words instead of initials. In a narrow row the words get smaller, and then icons or short names take their place.
- **Save** no longer closes the card. The button says **Saved ✓**, and a second tap takes that back.
- **Search** marks the word in the book at once. The form with the keyboard only opens if you have ticked an option in it.
- The review card shows the word in its sentence first, and its meaning when you ask for it. Words that you have not saved only come up if you choose that under **Word source**.
- Going back in the trail returns to the page of the definition that you left.
- Buttons and dictionaries are ticked and put in order in KOReader's own sorting window, and **Button texts and icons** has a row for every button. **Buttons shown in preview** lists those of other plugins, too.
- **Card height** is set with arrows, without the keyboard, and the window offers the usual value.
- The language follows KOReader, and the text size its dictionary window, until you choose them yourself.

## [6.2.5] - 2026-12-23

The first release after DisastrousPatience83. Versions up to 6.2.4 look for updates in the original repository, so this one has to be installed by hand once.

### Added

- A licence, the GNU Affero General Public License, version 3, and this changelog.

### Changed

- Updates come from `iamfoz/floating-dictionary.koplugin`. They are downloaded in the background, and a tap cancels them.
- **About** also shows the version with its build, and where updates come from.
- All saved words are kept in one file in KOReader's `settings` folder. The files of older versions, one for every book, are read once and left as they are.
- Words are saved as they are spelt, so that *Polish* and *polish* are two words.
- Patterns for highlights are lighter, unless you have chosen their darkness yourself.

### Fixed

- **Saved words** were lost when a book was renamed, moved or deleted, when it dropped out of KOReader's history, when the place for book metadata was changed, when the disk was full, and in some new books straight away.
- **The text of the book:** what is searched for, translated and saved is the text as it is printed. "river—which" was turned into "riverwhich", "couldn’t" was not found, and a word could be saved with the sentence of another one.
- **FastDict** never answered with KOReader's default settings. It now also finds other forms of a word, and dictionaries that were downloaded while a book is open. One folder that it could not read kept it from all dictionaries, and its two rows for index files ended with an error.
- **The card** covered the selected word, hid the last line of short definitions, cut off long headwords, dropped blank lines and the numbers of lists, had the wrong font in PDFs, and ran off the screen with long button texts, large text or thick borders.
- **Definitions** in Hebrew and Arabic start from the right, links are as black as the rest of the text, and most long tables no longer begin with an empty page.
- **Links** in definitions did nothing. A tap on one looks the word up now.
- **The trail** at the top of the card leads back to the very first word, not only over four steps.
- **The end of a look-up:** after Save, Translate, Search and buttons of other plugins, the next page turn opened the dictionary again.
- **Touches** reached the card although another window covered it. A long-press on a new word did not work while the card was open.
- **Wikipedia** looked up the word in the book when the card was already about another one, and covered the word on PDF pages.
- **Search** left the card, or KOReader's window, lying over the places that it found.
- **The small menu** covered the selected word or the definition, and could open after a quick tap had closed the card. If you removed all of its buttons, the default ones came back. Your choice of buttons from version 6.1.1 or older is valid again.
- **Buttons of other plugins** are hidden, greyed out and named as in KOReader's own window. They keep their places when their plugin is missing for a while, and one that does not work no longer hides the others. The number in the list under **Other plugins** is the place on the card, so that every **Move up** and **Move down** shows.
- **The review card** asked for words that you had marked as learnt, chose the same random words after every start of KOReader, and came up over the sleep screen or an open window.
- **The list of saved words and the flashcards** cut off long words, sentences and definitions, put words with accents after z, lost their place after every change, and made an e-ink screen flash at every tap.
- **Highlight styles** were drawn beyond the marked text, disappeared without the plugin, stopped KOReader's export to Markdown with an error, and became solid fills in PDF files. The rows of KOReader's own menu for colour, opacity and note marker are back.
- **Smart Highlight** took over some long-presses on a single word, and did not know phrases in Chinese and Japanese.
- **The updater** crashed on releases without a description, could leave half of a version behind, and restarted without saving the open book.
- **Vocabulary Builder** did not get the saved words in KOReader v2026.07 and newer.
- **Languages:** Portuguese and Brazilian Portuguese could not be chosen, a new language only showed everywhere after a restart, and long messages lost their end.
- **About** crashed KOReader if another plugin had a module with the same name.
- **Turning the screen** left the card and the windows of Word Review in the wrong size or place.
- **In interfaces written from right to left**, swipes and arrows go the way you read.

### Security

- Updates have to come over HTTPS and match the checksum that GitHub gives. Packages with links, or with paths that lead out of the plugin's folder, are refused.

## [6.2.4] - 2026-11-09

The last release by DisastrousPatience83, who created Floating Dictionary.

### Added

- Page-turn buttons go on to the next or previous dictionary at the end or the start of a definition.
- **About** in the menu, with the author's farewell.
- The arrows for the previous and the next result can be shown, hidden, moved, renamed or given an icon again, under **Buttons shown in preview**.

### Changed

- **Check for updates** and **Word Review** stand apart from the rest of the menu.
- The translations are up to date.

### Fixed

- **Move up** and **Move down** under **Buttons shown in preview** always change something that you can see.

## [6.2.0] - 2026-09-23

### Added

- The popup style **Kindle**: a panel across the edge of the screen, with a row of tabs for the buttons.
- A menu **Other plugins** for the buttons that other plugins add.
- Up to five buttons in the small menu instead of three, also from other plugins and with their own text.
- The plugin asks for a connection before it opens Wikipedia or Translate.

### Changed

- The small menu may be wider than 62 % of the screen.
- **Buttons shown in preview** lists only text buttons.
- The card closes before a button of another plugin does its work.

### Removed

- The display modes Personal, Minimal, Full and Language learner.
- **Select Mode** and **Extend Last Highlight**.

### Fixed

- Texts of your own for buttons were cut off.
- Look-ups inside definitions did not keep the position of the card.
- The small menu did not always find its buttons.

## [6.1.1] - 2026-09-22

### Fixed

- The small menu crashed KOReader.

## [6.1.0] - 2026-09-22

### Added

- Buttons of other dictionary plugins can be ordered, hidden, renamed and given an icon like the plugin's own ([#17]).

### Fixed

- Closing Wikipedia left the highlight behind and could open the dictionary again ([#19]).

## [6.0.0] - 2026-09-21

The oldest release on GitHub. Its package calls itself 6.0.1.

### Added

- **Check for updates** shows what is new on GitHub, and downloads and installs it.

### Fixed

- With **Smart Highlight** on, holding the finger still on several words opens KOReader's own menu instead of highlighting them ([#16]).

There are no notes about older versions.

[Unreleased]: https://github.com/iamfoz/floating-dictionary.koplugin/commits/main
[6.6.0]: https://github.com/iamfoz/floating-dictionary.koplugin/releases/tag/v6.6.0
[6.5.1]: https://github.com/iamfoz/floating-dictionary.koplugin/releases/tag/v6.5.1
[6.5.0]: https://github.com/iamfoz/floating-dictionary.koplugin/releases/tag/v6.5.0
[6.2.5]: https://github.com/iamfoz/floating-dictionary.koplugin/releases/tag/v6.2.5
[6.2.4]: https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin/releases/tag/v6.2.4
[6.2.0]: https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin/releases/tag/v6.2.0
[6.1.1]: https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin/releases/tag/v6.1.1
[6.1.0]: https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin/releases/tag/v6.1.0
[6.0.0]: https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin/releases/tag/v6.0.0
[#16]: https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin/issues/16
[#17]: https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin/issues/17
[#19]: https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin/issues/19
