#!/usr/bin/env python3
"""Generates the Wise EPUB reader test fixtures.

The fixtures are original public-domain content produced by this script.
Run it from the repository root or from this directory:

    python3 generate_epub_reader_fixtures.py
"""

from __future__ import annotations

import struct
import zlib
import zipfile
from pathlib import Path

FIXED_ZIP_TIME = (2026, 1, 1, 0, 0, 0)


def png_bytes(width: int, height: int, top: tuple[int, int, int],
              bottom: tuple[int, int, int], stripe: tuple[int, int, int]) -> bytes:
    """Creates a small deterministic RGB PNG without third-party packages."""
    rows = bytearray()
    for y in range(height):
        rows.append(0)
        mix = y / max(1, height - 1)
        color = (
            round(top[0] * (1 - mix) + bottom[0] * mix),
            round(top[1] * (1 - mix) + bottom[1] * mix),
            round(top[2] * (1 - mix) + bottom[2] * mix),
        )
        for x in range(width):
            if (y in (height // 2, height // 2 + 1)):
                pixel = stripe
            elif abs(x - width // 2) < 2:
                pixel = stripe
            else:
                pixel = color
            rows.extend(pixel)

    def chunk(kind: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + kind
            + data
            + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
        )

    signature = b"\x89PNG\r\n\x1a\n"
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return (
        signature
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(bytes(rows), 9))
        + chunk(b"IEND", b"")
    )


def chapter_xhtml(title: str, paragraphs: list[str], image: bool = False) -> str:
    body_parts: list[str] = [f"<h1>{title}</h1>"]
    for index, paragraph in enumerate(paragraphs):
        body_parts.append(f"<p>{paragraph}</p>")
        if image and index == 1:
            body_parts.append(
                '<figure><img src="../images/ridge.png" '
                'alt="A simple ridge over the horizon" />'
                "<figcaption>A small ridge above the valley.</figcaption></figure>"
            )
    return f"""<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml"
      xmlns:epub="http://www.idpf.org/2007/ops"
      xml:lang="en" lang="en">
<head>
  <meta charset="utf-8" />
  <title>{title}</title>
  <link rel="stylesheet" type="text/css" href="styles/book.css" />
</head>
<body>
{''.join(body_parts)}
</body>
</html>
"""


def write_epub(path: Path, files: dict[str, bytes]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(path, "w") as archive:
        mimetype = zipfile.ZipInfo("mimetype", FIXED_ZIP_TIME)
        mimetype.compress_type = zipfile.ZIP_STORED
        mimetype.external_attr = 0o644 << 16
        archive.writestr(mimetype, b"application/epub+zip")
        for name, data in files.items():
            info = zipfile.ZipInfo(name, FIXED_ZIP_TIME)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            archive.writestr(info, data)


def make_reader_epub(path: Path) -> None:
    dream_paragraphs = [
        "The quiet slope began below the old observatory, where the path bent "
        "between grey stones and tufts of dry grass. Mara stopped at the gate "
        "to count the ridges she remembered, then walked on with the map folded "
        "in her pocket.",
        "Every chapter of the journey carries a little more of the valley than "
        "the last. The wind moves through the pines with a steady rhythm, and "
        "the light changes as the afternoon leans toward evening.",
        "She had brought a notebook, a pencil and a small brass compass. The "
        "compass wavered near the iron fence, but the path was clear enough, "
        "and the distant tower gave her a fixed point to follow.",
        "At the second bend a wooden bench looked out over the fields. She sat "
        "for a moment and wrote down the landmarks: the broken wall, the red "
        "barn, the narrow bridge over the stream, and the row of poplars along "
        "the lane.",
        "The slope was not steep, but it was long. As she climbed, the sounds "
        "of the village faded and were replaced by the creak of branches and "
        "the occasional call of a bird moving from one hedge to another.",
        "By the time she reached the upper pasture, the sun had dropped behind "
        "the western ridge. Long shadows stretched across the grass and the "
        "first stars appeared above the silent hills.",
        "She rested on the milestone and read the weathered letters carved into "
        "its face. The stone was cold beneath her hand, and the inscription "
        "seemed to promise that every path, however quiet, eventually arrives "
        "somewhere worth seeing.",
    ]
    mountain_paragraphs = [
        "The observatory stood on the shoulder of the hill with its dome closed "
        "and its windows dark. Mara walked around the outside wall and found a "
        "narrow door with a brass handle and a sign that read: Ring for the "
        "caretaker.",
        "No one answered, so she continued along the ridge trail. The path here "
        "was bordered by low shrubs and scattered stones, and from time to time "
        "a gap in the trees revealed the whole valley spread out below her.",
        "There is a particular kind of silence that belongs to high places. It "
        "is not empty. It holds the sound of your own breathing, the rustle of "
        "your coat, and the far-off murmur of water finding its way downhill.",
        "She stopped at a viewing platform and took out her notebook again. The "
        "village looked like a handful of pale roofs beside a ribbon of river. "
        "Beyond it, the hills stepped back in layers until they met the sky.",
        "A sign on the platform explained that the ridge had once been the route "
        "for shepherds moving their flocks between the valley and the summer "
        "pastures. Mara traced the old trail with her finger and decided to "
        "follow it a little farther.",
        "The wind picked up as she left the shelter of the trees. She pulled her "
        "collar up and kept her eyes on the stones at her feet, counting the "
        "steps between one marker and the next to keep a steady pace.",
        "When she looked up again, the first lights were appearing in the "
        "valley. She turned back toward the observatory, glad that she had come "
        "this far, and made a note to return again in the morning.",
    ]
    slope_paragraphs = [
        "Morning brought a thin mist to the slope. Mara left the inn early and "
        "followed the lane past the mill, where the wheel stood still and the "
        "stream ran quietly under a low stone bridge.",
        "The lane climbed between hedges heavy with dew. She passed a small "
        "orchard on her left, its trees pruned into neat rows, and a field on "
        "her right where a single scarecrow kept watch over the grass.",
        "Farther up, the lane narrowed to a footpath that wound through a stand "
        "of birches. The bark of the trees caught the early light, and the "
        "leaves whispered together whenever the breeze moved through them.",
        "She paused at a wooden gate to check the map. A dotted line marked the "
        "way to the orchard on the far side of the slope, and a small note in "
        "the margin promised a fine view from the top of the hill.",
        "The path became steeper beyond the gate. Roots crossed the trail like "
        "steps, and she used them to climb, stopping once to look back at the "
        "valley and the river shining between the fields.",
        "At the crest the trees opened suddenly, and the whole southern slope "
        "lay before her. She could see the orchard, the barn, and a thin line "
        "of smoke rising from a chimney near the edge of the wood.",
        "She stood there for a long while without moving. The map was in her "
        "hand, but she no longer needed it. The path ahead was plain, and the "
        "morning was still young.",
    ]
    orchard_paragraphs = [
        "The midnight orchard was easy to find once the lantern was lit. Mara "
        "walked between the apple trees with the light held low, listening to "
        "the leaves and watching the shadows move across the grass.",
        "In the center of the orchard stood an old stone well with a wooden "
        "cover. She lifted the cover and looked down into the dark, where a "
        "small circle of sky was reflected far below.",
        "A bench had been built against the eastern wall, sheltered by a trellis "
        "of climbing roses. She sat there and wrote in her notebook: the "
        "midnight orchard is hidden behind the quiet slope, beside the lantern, "
        "and it is best visited when the rest of the valley is asleep.",
        "The lantern flickered when the wind came through the trees, but it did "
        "not go out. Its light touched the bark of the nearest trees and turned "
        "the apples overhead into small dark shapes against the stars.",
        "She thought about the people who had planted these trees, and about the "
        "seasons they must have watched from this same bench. The orchard felt "
        "less like a place on a map and more like a room that had been kept "
        "ready for her arrival.",
        "When the moon rose above the eastern wall, the shadows grew shorter "
        "and the path back to the gate became easy to see. She closed the "
        "notebook, tucked the pencil into its loop, and stood up slowly.",
        "Before leaving she hung a small ribbon on the lowest branch of the "
        "oldest tree. It was a way of saying she had been there, and a promise "
        "that she would come back when the orchard was in blossom.",
    ]
    return_paragraphs = [
        "The way down was quicker than the way up. Mara followed the footpath "
        "past the birches and the field of the scarecrow, and reached the mill "
        "before the sun had climbed high in the sky.",
        "At the mill she stopped to rest and listened to the water running under "
        "the bridge. A few leaves floated past, turning slowly in the current, "
        "and she remembered the ribbon she had left in the orchard.",
        "The village was waking as she walked through it. Shopkeepers were "
        "opening their shutters, a cart rattled down the lane, and the smell of "
        "bread drifted out from a bakery near the square.",
        "She bought a warm roll and ate it on the steps of the fountain while "
        "she read through her notes. Every page held a small piece of the walk: "
        "the bench, the ridge, the lantern, the quiet slope and the midnight "
        "orchard.",
        "When she reached the gate below the observatory, she looked back one "
        "last time. The hill seemed smaller in the clear morning light, but the "
        "path was still there, winding patiently between the stones.",
        "She closed her notebook and put it away. There would be other walks, "
        "other slopes and other orchards, but this one would stay with her for "
        "a long time, exactly as it had been on the night the lantern burned.",
        "And if anyone asked her how to find the place, she would tell them to "
        "follow the quiet slope until it opened into the midnight orchard, and "
        "to bring a lantern so the path would be clear.",
    ]

    css = """@charset "utf-8";
body {
  margin: 0;
  padding: 0;
  font-family: serif;
}
figure {
  margin: 1.5em 0;
  text-align: center;
}
figure img {
  max-width: 100%;
  height: auto;
}
figcaption {
  font-size: 0.9em;
  opacity: 0.75;
}
"""

    chapters = [
        ("Chapter 1: The Beginning", dream_paragraphs, False),
        ("Chapter 2: The Ridge", mountain_paragraphs, True),
        ("Chapter 3: The Slope", slope_paragraphs, False),
        ("Chapter 4: The Orchard", orchard_paragraphs, False),
        ("Chapter 5: The Return", return_paragraphs, False),
    ]

    files: dict[str, bytes] = {}
    files["META-INF/container.xml"] = b"""<?xml version="1.0" encoding="utf-8"?>
<container version="1.0"
  xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf"
      media-type="application/oebps-package+xml" />
  </rootfiles>
</container>
"""
    manifest_items = [
        '    <item id="nav" href="nav.xhtml" '
        'media-type="application/xhtml+xml" properties="nav" />',
        '    <item id="css" href="text/styles/book.css" '
        'media-type="text/css" />',
        '    <item id="cover-image" href="images/cover.png" '
        'media-type="image/png" properties="cover-image" />',
        '    <item id="ridge-image" href="images/ridge.png" '
        'media-type="image/png" />',
    ]
    spine_items = []
    for index, (title, paragraphs, has_image) in enumerate(chapters, start=1):
        chapter_id = f"chapter{index}"
        manifest_items.append(
            f'    <item id="{chapter_id}" '
            f'href="text/chapter{index}.xhtml" '
            'media-type="application/xhtml+xml" />'
        )
        spine_items.append(f'    <itemref idref="{chapter_id}" />')
        files[f"OEBPS/text/chapter{index}.xhtml"] = chapter_xhtml(
            title, paragraphs, image=has_image
        ).encode("utf-8")

    files["OEBPS/content.opf"] = f"""<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf"
         version="3.0" unique-identifier="pub-id"
         xml:lang="en">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="pub-id">urn:uuid:8f14e45f-ceea-467a-9d6f-1e6f6f7d1f40</dc:identifier>
    <dc:title>The Quiet Slope</dc:title>
    <dc:creator>Ada Lovelace</dc:creator>
    <dc:language>en</dc:language>
    <meta property="dcterms:modified">2026-01-01T00:00:00Z</meta>
    <meta name="cover" content="cover-image" />
  </metadata>
  <manifest>
{chr(10).join(manifest_items)}
  </manifest>
  <spine>
{chr(10).join(spine_items)}
  </spine>
</package>
""".encode("utf-8")

    files["OEBPS/nav.xhtml"] = b"""<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml"
      xmlns:epub="http://www.idpf.org/2007/ops"
      xml:lang="en" lang="en">
<head>
  <meta charset="utf-8" />
  <title>Contents</title>
  <link rel="stylesheet" type="text/css" href="text/styles/book.css" />
</head>
<body>
  <nav epub:type="toc" id="toc">
    <h1>Contents</h1>
    <ol>
      <li><a href="text/chapter1.xhtml">Part One: The Beginning</a>
        <ol>
          <li><a href="text/chapter1.xhtml">Chapter 1: The Beginning</a></li>
          <li><a href="text/chapter2.xhtml">Chapter 2: The Ridge</a></li>
        </ol>
      </li>
      <li><a href="text/chapter3.xhtml">Part Two: The Slope</a>
        <ol>
          <li><a href="text/chapter3.xhtml">Chapter 3: The Slope</a></li>
          <li><a href="text/chapter4.xhtml">Chapter 4: The Orchard</a></li>
          <li><a href="text/chapter5.xhtml">Chapter 5: The Return</a></li>
        </ol>
      </li>
    </ol>
  </nav>
</body>
</html>
"""
    files["OEBPS/text/styles/book.css"] = css.encode("utf-8")
    files["OEBPS/images/cover.png"] = png_bytes(
        160, 220, (20, 20, 20), (60, 60, 60), (220, 220, 200)
    )
    files["OEBPS/images/ridge.png"] = png_bytes(
        120, 80, (40, 50, 60), (180, 160, 120), (230, 230, 210)
    )

    write_epub(path, files)


def make_scripted_epub(path: Path) -> None:
    proof_script = """
    (function () {
      var target = document.getElementById('script-proof');
      if (target) target.textContent = 'SCRIPT RAN';
      document.body.setAttribute('data-script-ran', 'true');
      if (window.parent && window.parent !== window) {
        window.parent.postMessage({ type: 'scriptExecuted' }, '*');
      }
      try {
        if (window.flutter_inappwebview) {
          window.flutter_inappwebview.callHandler(
            'wiseEpubBridge',
            JSON.stringify({ type: 'scriptExecuted' })
          );
        }
      } catch (error) {
        // The bridge call is only a marker for the spike host.
      }
    })();
"""
    inline_handler = (
        "document.getElementById('script-proof').textContent='SCRIPT RAN';"
        "document.body.setAttribute('data-script-ran','true');"
    )

    files: dict[str, bytes] = {}
    files["META-INF/container.xml"] = b"""<?xml version="1.0" encoding="utf-8"?>
<container version="1.0"
  xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf"
      media-type="application/oebps-package+xml" />
  </rootfiles>
</container>
"""
    files["OEBPS/content.opf"] = b"""<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf"
         version="3.0" unique-identifier="pub-id"
         xml:lang="en">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="pub-id">urn:uuid:2f8e4d4c-4c8e-4d3c-9b8e-5c6f7a8b9c0d</dc:identifier>
    <dc:title>The Scripted Slope</dc:title>
    <dc:creator>Ada Lovelace</dc:creator>
    <dc:language>en</dc:language>
    <meta property="dcterms:modified">2026-01-01T00:00:00Z</meta>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml"
      media-type="application/xhtml+xml" properties="nav" />
    <item id="scripted" href="text/scripted.xhtml"
      media-type="application/xhtml+xml" />
    <item id="evil" href="scripts/evil.js"
      media-type="application/javascript" />
  </manifest>
  <spine>
    <itemref idref="scripted" />
  </spine>
</package>
"""
    files["OEBPS/nav.xhtml"] = b"""<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml"
      xmlns:epub="http://www.idpf.org/2007/ops"
      xml:lang="en" lang="en">
<head>
  <meta charset="utf-8" />
  <title>Contents</title>
</head>
<body>
  <nav epub:type="toc" id="toc">
    <h1>Contents</h1>
    <ol>
      <li><a href="text/scripted.xhtml">The Scripted Test</a></li>
    </ol>
  </nav>
</body>
</html>
"""
    files["OEBPS/text/scripted.xhtml"] = f"""<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml"
      xml:lang="en" lang="en">
<head>
  <meta charset="utf-8" />
  <title>The Scripted Test</title>
</head>
<body onload="{inline_handler}">
  <h1>The Scripted Test</h1>
  <p id="script-proof">The script did not run. This text is selectable and safe.</p>
  <p>If the scripted fixture had run its script, the sentence above would have
  changed to SCRIPT RAN and the spike host would have received a
  scriptExecuted event.</p>
  <p><a href="https://example.invalid/">An external link</a> must not navigate
  away from the loopback book.</p>
  <img src="https://example.invalid/wise-remote.png" alt="Remote image" />
  <script src="../scripts/evil.js"></script>
  <script><![CDATA[{proof_script}]]></script>
</body>
</html>
"""
    files["OEBPS/scripts/evil.js"] = (
        "document.getElementById('script-proof').textContent = 'SCRIPT RAN';\n"
        "if (window.flutter_inappwebview) {\n"
        "  window.flutter_inappwebview.callHandler('wiseEpubBridge',\n"
        "    JSON.stringify({ type: 'scriptExecuted' }));\n"
        "}\n"
    ).encode("utf-8")

    write_epub(path, files)


def main() -> None:
    directory = Path(__file__).resolve().parent
    make_reader_epub(directory / "reader.epub")
    make_scripted_epub(directory / "scripted.epub")
    print("Wrote reader.epub and scripted.epub")


if __name__ == "__main__":
    main()
