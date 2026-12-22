#!/usr/bin/env python3
"""Generate the StarDict fixtures the Lua tests expect.

Usage: python3 test/make_fixture.py <output_dir>
Then:  luajit run_tests.lua <output_dir>   (from the plugin directory)

Creates <output_dir>/dz/fixture.*    dictzip dict, sametypesequence=h, with .syn
        <output_dir>/plain/fixture.* plain .dict, sametypesequence=x, no .syn
"""
import functools
import os
import struct
import sys
import zlib

CHLEN = 64  # tiny chunks so reads in the tests cross chunk boundaries


def cmp_key(a: bytes, b: bytes) -> int:
    """stardict_strcmp: ASCII-caseless compare, bytewise strcmp tiebreak."""
    la, lb = a.lower(), b.lower()  # bytes.lower() only touches ASCII
    if la != lb:
        return -1 if la < lb else 1
    if a == b:
        return 0
    return -1 if a < b else 1


def write_ifo(path, bookname, wordcount, synwordcount, idxfilesize, seq):
    lines = [
        "StarDict's dict ifo file",
        "version=2.4.2",
        f"bookname={bookname}",
        f"wordcount={wordcount}",
    ]
    if synwordcount:
        lines.append(f"synwordcount={synwordcount}")
    lines += [f"idxfilesize={idxfilesize}", f"sametypesequence={seq}"]
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


def build(base, bookname, seq, entries, syns, dictzip):
    """entries: list of (word, definition) in any order; syns: {synword: headword-index-key}."""
    entries = sorted(
        enumerate(entries),
        key=functools.cmp_to_key(lambda x, y: cmp_key(x[1][0].encode(), y[1][0].encode())
                                 or (x[0] - y[0])),
    )
    dict_blob = b""
    idx = b""
    for _, (word, definition) in entries:
        data = definition.encode()
        idx += word.encode() + b"\0" + struct.pack(">II", len(dict_blob), len(data))
        dict_blob += data

    with open(base + ".idx", "wb") as f:
        f.write(idx)

    n_syn = 0
    if syns:
        # a syn maps to the idx position of the first entry with that headword
        heads = [w for _, (w, _) in entries]
        rows = sorted(
            ((s.encode(), heads.index(h)) for s, h in syns.items()),
            key=functools.cmp_to_key(lambda x, y: cmp_key(x[0], y[0])),
        )
        with open(base + ".syn", "wb") as f:
            for s, i in rows:
                f.write(s + b"\0" + struct.pack(">I", i))
        n_syn = len(rows)

    if dictzip:
        write_dictzip(base + ".dict.dz", dict_blob)
    else:
        with open(base + ".dict", "wb") as f:
            f.write(dict_blob)

    write_ifo(base + ".ifo", bookname, len(entries), n_syn, len(idx), seq)


def write_dictzip(path, data):
    chunks = [data[i:i + CHLEN] for i in range(0, len(data), CHLEN)] or [b""]
    comp = []
    for i, chunk in enumerate(chunks):
        c = zlib.compressobj(9, zlib.DEFLATED, -15)
        last = i == len(chunks) - 1
        # Fresh raw-deflate stream per chunk, so each can be inflated alone.
        comp.append(c.compress(chunk) + c.flush(zlib.Z_FINISH if last else zlib.Z_FULL_FLUSH))
    ra = struct.pack("<HHH", 1, CHLEN, len(chunks)) + b"".join(
        struct.pack("<H", len(c)) for c in comp)
    extra = b"RA" + struct.pack("<H", len(ra)) + ra
    header = (b"\x1f\x8b\x08\x04" + struct.pack("<I", 0) + b"\x02\x03"
              + struct.pack("<H", len(extra)) + extra)
    with open(path, "wb") as f:
        f.write(header + b"".join(comp)
                + struct.pack("<II", zlib.crc32(data) & 0xFFFFFFFF, len(data) & 0xFFFFFFFF))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else sys.exit(__doc__)
    os.makedirs(out + "/dz", exist_ok=True)
    os.makedirs(out + "/plain", exist_ok=True)

    build(out + "/dz/fixture", "Fixture fixture h", "h",
          [("apple", "<b>apple</b>: a fruit."),
           ("book", "<b>book</b>: bound pages, distinct from the capitalized entry."),
           ("book", "<b>book</b> (2): a second entry with the same headword."),
           ("Book", "<b>Book</b>: the capitalized entry."),
           ("zebra", "<b>zebra</b>: a striped animal."),
           ("яблуко", "<b>яблуко</b>: Ukrainian for apple.")],
          {"apples": "apple", "books": "book", "яблуками": "яблуко", "зебра": "zebra"},
          dictzip=True)

    build(out + "/plain/fixture", "Fixture fixture x", "x",
          [("cat", "<k>cat</k>kit<tr>kaet</tr> &amp; feline"),
           ("dog", "<k>dog</k>pes &lt;canine&gt;")],
          {}, dictzip=False)


if __name__ == "__main__":
    main()
