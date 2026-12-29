"""Headless PDFium integration and stress checks for the published executable."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "Tests" / "TestData"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", choices=("Debug", "Release"), default="Release")
    parser.add_argument("--exe", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    exe = (args.exe or ROOT / "Win64" / args.config / "TriplumPDF.exe").resolve()
    if not exe.is_file():
        raise FileNotFoundError(exe)
    environment = os.environ.copy()
    environment.pop("TRIPLUMPDF_TEST_PASSWORD", None)
    results = {}

    def run(arguments, expected, password=None):
        env = environment.copy()
        if password is not None:
            env["TRIPLUMPDF_TEST_PASSWORD"] = password
        start = time.perf_counter()
        process = subprocess.run(
            [str(exe), *map(str, arguments)], env=env, timeout=150,
            creationflags=subprocess.CREATE_NO_WINDOW, cwd=exe.parent,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        if process.returncode != expected:
            raise RuntimeError(f"Unexpected exit {process.returncode}, expected {expected}: {arguments[0]}")
        return round((time.perf_counter() - start) * 1000)

    with tempfile.TemporaryDirectory(prefix="TriplumPDF-") as temporary:
        temp = Path(temporary)
        unicode_pdf = temp / "Čćžšđ test.pdf"
        shutil.copyfile(DATA / "two-pages.pdf", unicode_pdf)
        corrupt = temp / "broken.pdf"
        corrupt.write_bytes(b"%PDF-1.7\ninvalid document\n")
        cases = [
            ("unicode", unicode_pdf, 2, None, DATA / "image-only.pdf"),
            ("image-only", DATA / "image-only.pdf", 1, None, unicode_pdf),
            ("large", DATA / "large.pdf", 100, None, unicode_pdf),
            ("encrypted", DATA / "encrypted.pdf", 1, "fixture", None),
        ]
        for name, document, pages, password, alternate in cases:
            report = temp / (name + ".json")
            command = ["--diagnose-pdf", document, report]
            if alternate:
                command.append(alternate)
            try:
                elapsed = run(command, 0, password)
            except RuntimeError as error:
                detail = report.read_text(encoding="utf-8-sig") if report.exists() else "No report"
                raise RuntimeError(f"{name}: {detail}") from error
            data = json.loads(report.read_text(encoding="utf-8-sig"))
            if (data["pages"] != pages or data["stress_requests"] != 120
                    or data["peak_working_set_bytes"] <= 0 or data["private_bytes"] <= 0):
                raise RuntimeError(f"Invalid diagnostics: {name}")
            data["process_ms"] = elapsed
            results[name] = data
        run(["--diagnose-pdf", DATA / "encrypted.pdf", temp / "wrong.json"], 1, "wrong")
        run(["--diagnose-pdf", corrupt, temp / "corrupt.json"], 1)
        run(["--diagnose-pdf", temp / "missing.pdf", temp / "missing.json"], 1)
        run(["--check-pdf", unicode_pdf, "Second page"], 0)
        run(["--check-pdf", DATA / "large.pdf", "search sample"], 0)
        run(["--check-pdf", DATA / "image-only.pdf", "absent"], 5)
        run(["--check-pdf", temp / "missing.pdf"], 2)
    output = json.dumps(results, indent=2)
    if args.report:
        args.report.write_text(output + "\n", encoding="utf-8")
    print(output)


if __name__ == "__main__":
    main()
