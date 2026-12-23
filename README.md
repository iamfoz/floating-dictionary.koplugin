# Floating Dictionary for ZenPM

This branch is a source for [ZenPM](https://github.com/xZenLabs/zen-pm), a package manager for jailbroken Kindles and
KOReader. It offers the releases of [Floating Dictionary](https://github.com/iamfoz/floating-dictionary.koplugin).

1. In ZenPM, open **Sources** from the menu with the three dots and choose **Add Source**.
2. Enter `https://raw.githubusercontent.com/iamfoz/floating-dictionary.koplugin/zenpm`.
3. Choose **Refresh** in the menu with the three dots.
4. Open the new source, **Floating Dictionary**, and install the plugin.

If ZenPM can't detect the format of the source, try again: it waits only a second for an answer.

`manifest.json` and `versions.json` are written by `update.py`, which has to run after each release.
