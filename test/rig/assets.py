"""Builds the book and the StarDict dictionaries the scenarios use.

Everything is generated, so the repository holds no binary fixtures.
"""
import importlib.util
import os
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location(
    "make_fixture", os.path.join(os.path.dirname(HERE), "make_fixture.py"))
_fixture = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_fixture)

LONG_ENTRY = "<h3>set</h3>" + "".join(
    f"<p><b>{i}.</b> <i>v.t.</i> Sense number {i} of a deliberately long entry, with enough words in it to "
    "wrap over several lines on a small screen and force scrolling.</p>" for i in range(1, 41))

ENGLISH = [
    ("apple", "<b>apple</b> <i>n.</i> The round fruit of a tree of the rose family."),
    ("river", '<div class="hw">river</div><ol><li>A large natural <a href="bword://stream">stream</a> '
              "of water.</li><li>A copious flow.</li></ol>"),
    ("stream", '<b>stream</b> <i>n.</i> A small narrow <a href="bword://river">river</a>.'),
    ("set", LONG_ENTRY),
    ("run", "<b>run</b> <i>v.</i> To move at a speed faster than a walk."),
    ("run", "<b>run</b> <i>n.</i> An act of running."),
    ("well-known", "<b>well-known</b> <i>adj.</i> Known widely."),
    ("table", "<table><tr><td>one</td><td>two</td></tr><tr><td>three</td><td>four</td></tr></table>"),
    ("quote", "<b style='color:red'>quote</b> \"double\" 'single' &amp; ampersand &lt;tag&gt; 100% %1"),
    ("empty", ""),
    ("cafe", "<b>cafe</b> A small restaurant."),
    ("naive", "<b>naïve</b> Showing a lack of experience."),
    ("dog", "<b>dog</b> <i>n.</i> A domesticated carnivorous mammal."),
    ("light", "<b>light</b> <i>n.</i> The natural agent that makes things visible."),
    # An entry whose synonym list holds a very common word: it must not be shown before the word itself.
    ("jukes, the", "<b>Jukes, The</b> A pseudonym used in a study of heredity."),
    ("the", "<b>the</b> <i>def. art.</i> Used to point forward to a following noun."),
]
ENGLISH_SYNONYMS = {"apples": "apple", "rivers": "river", "running": "run", "ran": "run", "dogs": "dog",
                    "the": "jukes, the"}
SPANISH = [
    ("éxito", "éxito m. Resultado feliz de un negocio."),
    ("está", "está. 3.ª persona del verbo estar."),
    ("niño", "niño, ña. Que está en la niñez."),
    ("río", "río m. Corriente de agua continua."),
    ("run", "run: correr; carrera."),
    ("river", "river: río."),
]
PLAIN = [
    ("river", "plain river\nline two\n\n   indented line three"),
    ("dog", "plain dog " * 60),
    ("日本", "Japan"),
    ("سلام", "peace; hello"),
]
PLAIN_NAME = "Rig Plain Dictionary With A Very Long Name That Will Not Fit On One Line Of The Card"

PAGE = """<p>The river ran past the old apple tree, and a small stream joined the river near the well-known café. The dog likes to run. Running dogs run far.</p>
<p>"Quote," she said, "set the table by the light." It was naive, perhaps; but the apples were ripe (and the rivers were high).</p>
<p lang="es">El niño está junto al río. Éxito y éxito son la misma palabra. ¿Está claro?</p>
<p>Mixed scripts: 日本 and سلام and Ελλάδα and яблоко appear on this line.</p>
<p>A pneumonoultramicroscopicsilicovolcanoconiosis is a very long word, as is <i>antidisestablishmentarianism</i>.</p>
"""
FILLER = "".join(
    f"<p>Paragraph {i}. The quick brown fox jumps over the lazy dog while the river runs to the sea and the light "
    "fades slowly behind the table mountain.</p>" for i in range(1, 60))


def _page(title, body):
    return ('<?xml version="1.0" encoding="utf-8"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>'
            f"{title}</title></head><body><h2>{title}</h2>{body}</body></html>")


def make_dictionaries(dest):
    os.makedirs(dest, exist_ok=True)
    _fixture.build(dest + "/english", "Rig English", "h", ENGLISH, ENGLISH_SYNONYMS, dictzip=True)
    _fixture.build(dest + "/spanish", "Rig Español", "m", SPANISH, {}, dictzip=False)
    _fixture.build(dest + "/plainlong", PLAIN_NAME, "m", PLAIN, {}, dictzip=False)


def make_book(path, title="Rig Book", ident="rig-1"):
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("mimetype", "application/epub+zip", zipfile.ZIP_STORED)
        z.writestr("META-INF/container.xml",
                   '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
                   '<rootfiles><rootfile full-path="c.opf" media-type="application/oebps-package+xml"/></rootfiles></container>')
        z.writestr("c.opf",
                   '<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="i">'
                   f'<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>{title}</dc:title>'
                   "<dc:creator>Test Author</dc:creator><dc:language>en</dc:language>"
                   f'<dc:identifier id="i">{ident}</dc:identifier></metadata><manifest>'
                   '<item id="a" href="a.xhtml" media-type="application/xhtml+xml"/>'
                   '<item id="b" href="b.xhtml" media-type="application/xhtml+xml"/>'
                   '<item id="n" href="t.ncx" media-type="application/x-dtbncx+xml"/></manifest>'
                   '<spine toc="n"><itemref idref="a"/><itemref idref="b"/></spine></package>')
        z.writestr("t.ncx",
                   '<?xml version="1.0"?><ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><head/>'
                   f"<docTitle><text>{title}</text></docTitle><navMap>"
                   '<navPoint id="1" playOrder="1"><navLabel><text>One</text></navLabel><content src="a.xhtml"/></navPoint>'
                   '<navPoint id="2" playOrder="2"><navLabel><text>Two</text></navLabel><content src="b.xhtml"/></navPoint>'
                   "</navMap></ncx>")
        z.writestr("a.xhtml", _page("Chapter One", PAGE))
        z.writestr("b.xhtml", _page("Chapter Two", FILLER))


PDF_LINES = [
    "The river ran past the old mill, and a small stream",
    "joined the river near the bridge. Sums are a computation,",
    "said the dog; light on the table.",
]


def make_pdf(path):
    text = b" ".join(b"(" + line.encode("latin-1") + b") Tj T*" for line in PDF_LINES)
    stream = b"BT /F1 18 Tf 24 TL 50 720 Td " + text + b" ET"
    objects = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
        b"<< /Length %d >>\nstream\n%s\nendstream" % (len(stream), stream),
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    ]
    out, offsets = b"%PDF-1.4\n", []
    for number, body in enumerate(objects, 1):
        offsets.append(len(out))
        out += b"%d 0 obj\n%s\nendobj\n" % (number, body)
    table = b"".join(b"%010d 00000 n \n" % offset for offset in offsets)
    out += b"xref\n0 %d\n0000000000 65535 f \n%strailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (
        len(objects) + 1, table, len(objects) + 1, len(out))
    with open(path, "wb") as f:
        f.write(out)
