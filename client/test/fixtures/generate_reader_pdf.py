#!/usr/bin/env python3
"""Generates the Wise PDF reader test fixture."""

from pathlib import Path


def build_pdf(path: Path) -> None:
    objects: dict[int, bytes] = {}

    def put(obj_id: int, body: str | bytes) -> None:
        objects[obj_id] = body.encode("latin-1") if isinstance(body, str) else body

    page_count = 12
    page_ids = [10 + i for i in range(page_count)]
    content_ids = [30 + i for i in range(page_count)]

    sizes = [
        (612, 792), (420, 595), (612, 792), (595, 842),
        (612, 792), (420, 595), (612, 792), (595, 842),
        (612, 792), (420, 595), (612, 792), (595, 842),
    ]
    rotated_pages = {3: 90, 8: 270}

    put(1, "<< /Type /Catalog /Pages 2 0 R /Outlines 3 0 R /PageMode /UseOutlines >>")
    kids = " ".join(f"{pid} 0 R" for pid in page_ids)
    put(2, f"<< /Type /Pages /Kids [{kids}] /Count {page_count} >>")
    put(3, "<< /Type /Outlines /First 50 0 R /Last 53 0 R /Count 6 >>")
    put(4, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")

    for index in range(page_count):
        number = index + 1
        width, height = sizes[index]
        lines = [
            f"Wise Reader Fixture - Page {number}",
            "A generated page with selectable text for the PDF reader.",
            f"This is page {number} of twelve and the word reader appears here.",
        ]
        if number in (4, 9, 12):
            lines.append("The search word needle appears on this page.")
        if number == 3:
            lines.append("This page is rotated ninety degrees.")
        if number == 8:
            lines.append("This page is rotated two hundred seventy degrees.")
        if number == 2:
            lines.append("This page has a smaller custom page size.")
        content_lines = ["BT", "/F1 24 Tf", f"40 {height - 80} Td", f"({lines[0]}) Tj", "/F1 14 Tf"]
        y = height - 116
        for line in lines[1:]:
            content_lines.append(f"1 0 0 1 40 {y} Tm")
            content_lines.append(f"({line}) Tj")
            y -= 22
        content_lines.append("ET")
        stream = ("\n".join(content_lines) + "\n").encode("latin-1")
        put(
            content_ids[index],
            f"<< /Length {len(stream)} >>\nstream\n".encode("latin-1")
            + stream
            + b"endstream",
        )
        rotate = f" /Rotate {rotated_pages[number]}" if number in rotated_pages else ""
        put(
            page_ids[index],
            f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {width} {height}]{rotate} "
            f"/Resources << /Font << /F1 4 0 R >> >> /Contents {content_ids[index]} 0 R >>",
        )

    # Nested outline: Part One -> chapters 1-2, Part Two -> chapters 3-4.
    put(50, f"<< /Title (Part One) /Parent 3 0 R /First 51 0 R /Last 52 0 R /Count 2 /Next 53 0 R /Dest [{page_ids[0]} 0 R /Fit] >>")
    put(51, f"<< /Title (Chapter 1) /Parent 50 0 R /Next 52 0 R /Dest [{page_ids[0]} 0 R /Fit] >>")
    put(52, f"<< /Title (Chapter 2) /Parent 50 0 R /Dest [{page_ids[1]} 0 R /Fit] >>")
    put(53, f"<< /Title (Part Two) /Parent 3 0 R /First 54 0 R /Last 55 0 R /Count 2 /Prev 50 0 R /Dest [{page_ids[4]} 0 R /Fit] >>")
    put(54, f"<< /Title (Chapter 3) /Parent 53 0 R /Next 55 0 R /Dest [{page_ids[4]} 0 R /Fit] >>")
    put(55, f"<< /Title (Chapter 4) /Parent 53 0 R /Dest [{page_ids[8]} 0 R /Fit] >>")

    max_id = max(objects)
    chunks = [b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n"]
    offsets: dict[int, int] = {}
    cursor = len(chunks[0])
    for obj_id in sorted(objects):
        offsets[obj_id] = cursor
        chunk = f"{obj_id} 0 obj\n".encode("latin-1") + objects[obj_id] + b"\nendobj\n"
        chunks.append(chunk)
        cursor += len(chunk)
    xref_offset = cursor
    xref = [f"xref\n0 {max_id + 1}\n".encode("latin-1"), b"0000000000 65535 f \n"]
    for obj_id in range(1, max_id + 1):
        if obj_id in offsets:
            xref.append(f"{offsets[obj_id]:010d} 00000 n \n".encode("latin-1"))
        else:
            xref.append(b"0000000000 65535 f \n")
    trailer = (
        f"trailer\n<< /Size {max_id + 1} /Root 1 0 R >>\nstartxref\n{xref_offset}\n%%EOF\n"
    ).encode("latin-1")
    path.write_bytes(b"".join(chunks + xref + [trailer]))


def build_image_only_pdf(path: Path) -> None:
    """Writes a one-page PDF with only a rectangle and no text operators."""
    stream = b"0.5 0.5 0.5 rg 40 40 220 320 re f\n"
    objects = {
        1: b"<< /Type /Catalog /Pages 2 0 R >>",
        2: b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        3: (
            b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] "
            b"/Resources << >> /Contents 4 0 R >>"
        ),
        4: (
            f"<< /Length {len(stream)} >>\nstream\n".encode("latin-1")
            + stream
            + b"endstream"
        ),
    }
    chunks = [b"%PDF-1.4\n"]
    offsets: dict[int, int] = {}
    cursor = len(chunks[0])
    for obj_id in sorted(objects):
        offsets[obj_id] = cursor
        chunk = f"{obj_id} 0 obj\n".encode("latin-1") + objects[obj_id] + b"\nendobj\n"
        chunks.append(chunk)
        cursor += len(chunk)
    xref_offset = cursor
    xref = [b"xref\n0 5\n0000000000 65535 f \n"]
    for obj_id in range(1, 5):
        xref.append(f"{offsets[obj_id]:010d} 00000 n \n".encode("latin-1"))
    trailer = (
        f"trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n{xref_offset}\n%%EOF\n"
    ).encode("latin-1")
    path.write_bytes(b"".join(chunks + xref + [trailer]))


if __name__ == "__main__":
    fixture_dir = Path(__file__).parent
    build_pdf(fixture_dir / "reader.pdf")
    build_image_only_pdf(fixture_dir / "reader_no_text.pdf")
