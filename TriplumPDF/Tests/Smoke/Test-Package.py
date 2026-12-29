"""Verify a portable ZIP and run the headless suite from the extracted folder."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("zip", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="TriplumPDF-package-") as temp:
        destination = Path(temp)
        with zipfile.ZipFile(args.zip) as archive:
            for entry in archive.infolist():
                target = (destination / entry.filename).resolve()
                if not target.is_relative_to(destination.resolve()):
                    raise RuntimeError("Invalid ZIP path")
            archive.extractall(destination)
        app = destination / "TriplumPDF"
        for name in ("TriplumPDF.exe", "pdfium.dll", "WebView2Loader.dll",
                     "Licenses/Pdfium/pdfium.txt", "Licenses/Lucide.txt",
                     "Languages/en.json", "Languages/sr.json", "Help/en/index.html"):
            if not (app / name).is_file():
                raise RuntimeError(f"Missing package file: {name}")
        for name, source in (("TriplumPDF.exe", ROOT / "Win64/Release/TriplumPDF.exe"),
                             ("pdfium.dll", ROOT / "Dependencies/Pdfium/x64/bin/pdfium.dll")):
            if digest(app / name) != digest(source):
                raise RuntimeError(f"Package differs from build: {name}")
        subprocess.run([sys.executable, str(Path(__file__).with_name("Test-Phase1.py")),
                        "--exe", str(app / "TriplumPDF.exe")], check=True)
    print("Portable package verified.")


if __name__ == "__main__":
    main()
