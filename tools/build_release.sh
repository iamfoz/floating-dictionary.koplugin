#!/bin/sh
# Packs the last commit into floatingdictionary.koplugin.zip, the file to attach to a
# release on GitHub. The tag of the release has to be the version in _meta.lua. Readers
# see its description before they install the update.
set -e
cd "$(dirname "$0")/.."
if ! git diff --quiet HEAD; then
	echo "Note: changes that are not committed are not in the zip file." >&2
fi
git archive --format=zip --prefix=floatingdictionary.koplugin/ -o floatingdictionary.koplugin.zip HEAD
version=$(git show HEAD:_meta.lua | sed -n 's/.*version = "\([^"]*\)".*/\1/p')
echo "floatingdictionary.koplugin.zip holds version $version build $(git rev-parse --short HEAD)."
