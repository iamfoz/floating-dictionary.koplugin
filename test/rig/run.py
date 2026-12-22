#!/usr/bin/env python3
"""End-to-end tests: runs scenarios inside the real KOReader, headless.

    python3 test/rig/run.py --koreader DIR [scenario ...] [-j N] [--out DIR] [-v]

DIR is an unpacked desktop Linux build of KOReader (the folder with reader.lua and ./luajit).
KOREADER_DIR in the environment does the same. A scenario is a name from test/rig/scenarios/ or
the path of a file; without any, everything in that folder runs. See README.md for how to write one.
"""
import argparse
import concurrent.futures
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import assets  # noqa: E402

DEFAULT_SIZE = "1072x1448"
DPI = {"600x800": "167", "800x600": "167"}

# Lines in KOReader's log that mean something broke, even if every check passed.
LOG_ERRORS = re.compile(
    r"attempt to|stack traceback|bad argument|Segmentation|PANIC|error in handler|"
    r"FloatingDictionary.*(?:failed|error)|FastDict:.*error|WordReview:.*(?:fail|error)|Patching failed|"
    r"syntax error", re.I)


def header(source, name, default=None):
    values = re.findall(rf"^--@{name}[ \t]*(.*?)[ \t]*$", source, re.M)
    return values if default is list else (values[0] if values else default)


def prepare(source, home, args):
    for folder in ("plugins", "patches", "settings", "books", "data/dict"):
        os.makedirs(os.path.join(home, folder))
    shutil.copytree(args.plugin, home + "/plugins/floatingdictionary.koplugin",
                    ignore=shutil.ignore_patterns(".git", "test", "__pycache__"))
    shutil.copy(HERE + "/driver.lua", home + "/patches/2-driver.lua")
    if header(source, "dicts", "rig") != "none":
        assets.make_dictionaries(home + "/data/dict/rig")
    assets.make_book(home + "/books/rig.epub")
    assets.make_book(home + "/books/second.epub", "Second Book", "rig-2")
    assets.make_pdf(home + "/books/rig.pdf")
    settings = [
        "color_rendering = true",
        "quickstart_shown_version = 209912010000",
        f'home_dir = "{home}/books"',
        "auto_standby_timeout_seconds = -1",
        f'extra_plugin_paths = {{ "{home}/plugins/" }}',
        'plugins_disabled = { coverbrowser = true }',
        # The review card on opening a book would cover the page; scenarios about it turn it on.
        "floatingdictionary_wordreview_on_open = false",
    ]
    settings += [s.strip()[1:-1] for s in header(source, "settings", list)]
    with open(home + "/settings.reader.lua", "w", encoding="utf8") as f:
        f.write("return {\n" + ",\n".join(settings) + "\n}\n")


def jobs(path):
    """One run per screen size and per variant that the scenario lists."""
    with open(path, encoding="utf8") as f:
        source = f.read()
    return [(path, size, variant) for size in header(source, "size", DEFAULT_SIZE).split()
            for variant in header(source, "variants", "-").split()]


def run(job, args):
    path, size, variant = job
    name = os.path.splitext(os.path.basename(path))[0]
    if len({s for _, s, _ in jobs(path)}) > 1:
        name += "@" + size
    if variant != "-":
        name += "@" + variant
    out = os.path.join(args.out, name)
    shutil.rmtree(out, ignore_errors=True)
    home = out + "/home"
    with open(path, encoding="utf8") as f:
        source = f.read()
    prepare(source, home, args)
    width, height = size.split("x")
    env = dict(os.environ, KO_HOME=home, HOME=out, LC_ALL="C.UTF-8", FD_OUT=out, FD_SCENARIO=os.path.abspath(path),
               FD_VARIANT=variant, FD_RIG=HERE,
               SDL_VIDEO_DRIVER="dummy", SDL_RENDER_DRIVER="software", SDL_AUDIO_DRIVER="dummy",
               EMULATE_READER_W=width, EMULATE_READER_H=height, EMULATE_READER_DPI=DPI.get(size, "300"),
               # A test must never reach the network.
               http_proxy="http://127.0.0.1:9", https_proxy="http://127.0.0.1:9")
    book = header(source, "book", "rig.epub")
    command = ["./luajit", "reader.lua", home + "/books" + ("" if book == "none" else "/" + book)]
    if args.isolate:
        command = ["unshare", "-n", "--"] + command
    started, problems = time.time(), []
    with open(out + "/log.txt", "wb") as log:
        for number in range(1, int(header(source, "runs", "1")) + 1):
            env["FD_RUN"] = str(number)
            process = subprocess.Popen(command, cwd=args.koreader, env=env, stdout=log, stderr=subprocess.STDOUT)
            try:
                code = process.wait(args.timeout)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
                code = "timed out"
            if code != 0:
                problems.append(f"run {number}: exit code {code}")
    report = ""
    if os.path.exists(out + "/report.txt"):
        with open(out + "/report.txt", encoding="utf8", errors="replace") as f:
            report = f.read()
    with open(out + "/log.txt", encoding="utf8", errors="replace") as f:
        expected = re.compile(header(source, "expect", "(?!)"))  # log lines that belong to the scenario
        problems += ["KOReader log: " + line[:300] for line in f.read().splitlines()
                     if LOG_ERRORS.search(line) and not expected.search(line)]
    if report.count("DONE ") != int(header(source, "runs", "1")):
        problems.append("the scenario did not reach its end")
    return name, not problems and "FAIL" not in report, time.time() - started, report, problems


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("scenarios", nargs="*")
    parser.add_argument("--koreader", default=os.environ.get("KOREADER_DIR"))
    parser.add_argument("--plugin", default=PLUGIN, help="plugin folder to test (default: this checkout)")
    parser.add_argument("--out", help="keep screenshots, logs and data here (default: a temporary folder)")
    parser.add_argument("-j", "--jobs", type=int, default=os.cpu_count() or 2)
    parser.add_argument("--timeout", type=float, default=90)
    parser.add_argument("-v", "--verbose", action="store_true", help="print the full report of every scenario")
    args = parser.parse_args()
    if not args.koreader or not os.path.exists(os.path.join(args.koreader, "reader.lua")):
        parser.error("point --koreader (or KOREADER_DIR) at an unpacked KOReader for desktop Linux")
    folder = HERE + "/scenarios"
    paths = [s if os.path.exists(s) else f"{folder}/{s}.lua" for s in args.scenarios] or sorted(
        os.path.join(folder, f) for f in os.listdir(folder) if f.endswith(".lua"))
    work = [job for path in paths for job in jobs(path)]
    args.out = os.path.abspath(args.out) if args.out else tempfile.mkdtemp(prefix="fdrig-")
    args.isolate = subprocess.run(["unshare", "-n", "true"], capture_output=True).returncode == 0
    failed = 0
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        for name, ok, seconds, report, problems in pool.map(lambda job: run(job, args), work):
            failed += not ok
            print(f"{'PASS' if ok else 'FAIL'}  {name}  {seconds:.1f}s")
            if args.verbose or not ok:
                print("".join("      " + line + "\n" for line in report.splitlines() + problems
                              if args.verbose or not line.startswith(("OK", "SHOT", "DONE"))), end="")
    print(f"{len(work) - failed} of {len(work)} runs passed. Output: {args.out}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
