#!/usr/bin/env python3
"""Writes manifest.json and versions.json anew from the releases on GitHub. It needs GitHub's gh tool.

Run it after each release:
    git switch zenpm && python3 update.py && git commit -am "Offer the latest release" && git push
"""
import json
import subprocess

REPO = "iamfoz/floating-dictionary.koplugin"
ZIP = "floatingdictionary.koplugin.zip"
RAW = f"https://raw.githubusercontent.com/{REPO}"


def github(path):
    return json.loads(subprocess.check_output(["gh", "api", f"repos/{REPO}{path}"]))


def write(name, content):
    with open(name, "w", encoding="utf-8") as file:
        json.dump(content, file, ensure_ascii=False, indent=2)
        file.write("\n")


releases = {}
for release in github("/releases?per_page=100"):
    files = [{
        "name": asset["name"],
        "url": asset["browser_download_url"],
        "size": asset["size"],
        "digest": asset["digest"],
    } for asset in release["assets"] if asset["name"] == ZIP]
    if files and not release["draft"] and not release["prerelease"]:
        releases[release["tag_name"]] = {"tag_name": release["tag_name"], "name": release["name"], "assets": files}

latest = github("/releases/latest")
tag = latest["tag_name"]
manifest = {
    "schema_version": "1",
    "repo": {
        "id": "floating-dictionary",
        "name": "Floating Dictionary",
        "url": f"{RAW}/zenpm",
    },
    "packages": [{
        # ZenPM shows its own catalogue's package when another source has one with the same ID,
        # so this must stay an ID that the catalogue doesn't use.
        "id": "floating-dictionary-iamfoz",
        "name": "Floating Dictionary",
        "version": tag.removeprefix("v"),
        "description": github("")["description"],
        "author": REPO.split("/")[0],
        "category": "reference",
        "platforms": ["koreader"],
        "dependencies": [],
        "conflicts": ["floatdict"],
        "size": str(releases[tag]["assets"][0]["size"]),
        "source": f"https://github.com/{REPO}",
        "source_type": "release",
        "source_asset": ZIP,
        "plugin_module": ZIP.removesuffix(".koplugin.zip"),
        "published_at": latest["published_at"],
        "readme_url": f"{RAW}/{tag}/README.md",
        "release_notes_url": f"{RAW}/{tag}/CHANGELOG.md",
        "versions_url": "versions.json",
    }],
}
write("manifest.json", manifest)
write("versions.json", {"releases": list(releases.values())})
print("The source offers", tag)
