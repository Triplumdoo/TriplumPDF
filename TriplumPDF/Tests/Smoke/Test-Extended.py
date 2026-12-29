"""Extended headless checks with temporary, deterministic PDF fixtures."""
import argparse
import json
import os
from pathlib import Path
import random
import subprocess
import tempfile
import time
import zlib

ROOT = Path(__file__).resolve().parents[2]


def make_pdf(path, pages, image=False):
    objects = [b"", b"", b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]

    def stream(data, attributes=b""):
        packed = zlib.compress(data)
        return (b"<< /Length " + str(len(packed)).encode() + b" /Filter /FlateDecode " +
                attributes + b" >>\nstream\n" + packed + b"\nendstream")

    image_id = None
    if image:
        pixels = random.Random(17).randbytes(2048 * 1536 * 3)
        objects.append(stream(pixels, b"/Type /XObject /Subtype /Image /Width 2048 /Height 1536 "
                                      b"/ColorSpace /DeviceRGB /BitsPerComponent 8"))
        image_id = len(objects)
    page_ids = []
    for number in range(1, pages + 1):
        lines = [f"BT /F1 11 Tf 40 750 Td (Search sample page {number}) Tj".encode()]
        lines.extend(f"0 -15 Td (Line {line}: sample text for rendering and search.) Tj".encode()
                     for line in range(40))
        if number == pages:
            lines.append(b"0 -15 Td (unique-final-marker) Tj")
        lines.append(b"ET")
        if image_id:
            lines.append(b"q 500 0 0 375 40 120 cm /Im0 Do Q")
        objects.append(stream(b"\n".join(lines)))
        content_id = len(objects)
        image_resource = f" /XObject << /Im0 {image_id} 0 R >>" if image_id else ""
        page = (f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] "
                f"/Resources << /Font << /F1 3 0 R >>{image_resource} >> "
                f"/Contents {content_id} 0 R >>")
        objects.append(page.encode())
        page_ids.append(len(objects))
    objects[0] = b"<< /Type /Catalog /Pages 2 0 R >>"
    kids = " ".join(f"{index} 0 R" for index in page_ids)
    objects[1] = f"<< /Type /Pages /Count {pages} /Kids [{kids}] >>".encode()
    with path.open("wb") as output:
        output.write(b"%PDF-1.7\n%\xe2\xe3\xcf\xd3\n")
        offsets = [0]
        for index, obj in enumerate(objects, 1):
            offsets.append(output.tell())
            output.write(f"{index} 0 obj\n".encode() + obj + b"\nendobj\n")
        xref = output.tell()
        output.write(f"xref\n0 {len(offsets)}\n0000000000 65535 f \n".encode())
        for offset in offsets[1:]:
            output.write(f"{offset:010d} 00000 n \n".encode())
        output.write(f"trailer\n<< /Size {len(offsets)} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode())


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", choices=("Debug", "Release"), default="Release")
    args = parser.parse_args()
    exe = ROOT / "Win64" / args.config / "TriplumPDF.exe"
    environment = os.environ.copy()
    environment.pop("TRIPLUMPDF_TEST_PASSWORD", None)

    def run(arguments, expected=0):
        start = time.perf_counter()
        result = subprocess.run([str(exe), *map(str, arguments)], cwd=exe.parent, env=environment,
                                creationflags=subprocess.CREATE_NO_WINDOW, timeout=180,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if result.returncode != expected:
            raise RuntimeError(f"{arguments[0]} returned {result.returncode}, expected {expected}")
        return round((time.perf_counter() - start) * 1000)

    with tempfile.TemporaryDirectory(prefix="TriplumPDF-extended-") as temporary:
        root = Path(temporary)
        results = {}
        for name, pages, image in (("text-1000", 1000, False), ("image-20", 20, True)):
            document = root / (name + ".pdf")
            make_pdf(document, pages, image)
            report = root / (name + ".json")
            elapsed = run(["--diagnose-pdf", document, report])
            data = json.loads(report.read_text(encoding="utf-8-sig"))
            if data["pages"] != pages or data["stress_requests"] != 120:
                raise RuntimeError(f"Invalid diagnostics for {name}")
            search_ms = run(["--check-pdf", document, "unique-final-marker"])
            results[name] = {**data, "file_bytes": document.stat().st_size,
                             "process_ms": elapsed, "last_page_search_ms": search_ms}
            truncated = root / (name + "-truncated.pdf")
            with document.open("rb") as source:
                truncated.write_bytes(source.read(512))
            run(["--diagnose-pdf", truncated, root / "broken.json"], 1)
        print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
