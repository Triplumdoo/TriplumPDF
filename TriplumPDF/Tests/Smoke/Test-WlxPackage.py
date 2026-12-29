"""Verify the Total Commander installer manifest and test the extracted plugin."""
import argparse
import configparser
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("zip", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as temporary:
        destination = Path(temporary)
        with zipfile.ZipFile(args.zip) as archive:
            names = archive.namelist()
            if "pluginst.inf" not in names:
                raise RuntimeError("Missing root pluginst.inf")
            manifest = configparser.ConfigParser(interpolation=None)
            raw = archive.read("pluginst.inf")
            if b"\n" in raw.replace(b"\r\n", b""):
                raise RuntimeError("Installer manifest must use CRLF")
            manifest.read_string(raw.decode("ascii"))
            settings = manifest["plugininstall"]
            if (settings["type"] != "wlx" or settings["file"] != "TriplumPDF.wlx64"
                    or settings["defaultdir"] != "TriplumPDF" or not settings["description"]
                    or f'TriplumPDF-{settings["version"]}-wlx64.zip' != args.zip.name):
                raise RuntimeError("Invalid installer manifest")
            for name in names:
                if not (destination / name).resolve().is_relative_to(destination.resolve()):
                    raise RuntimeError("Invalid archive path")
            for name in ("TriplumPDF.wlx64", "pdfium.dll"):
                if name not in names:
                    raise RuntimeError(f"Missing root file: {name}")
            if not any(name.startswith("Licenses/Pdfium/") for name in names):
                raise RuntimeError("Missing PDFium notices")
            archive.extractall(destination)
        for name, source in (
            ("TriplumPDF.wlx64", ROOT / "Wlx/Win64/Release/TriplumPDF.wlx64"),
            ("pdfium.dll", ROOT / "Dependencies/Pdfium/x64/bin/pdfium.dll"),
        ):
            if hashlib.sha256((destination / name).read_bytes()).digest() != hashlib.sha256(source.read_bytes()).digest():
                raise RuntimeError(f"Package differs from build: {name}")
        subprocess.run([sys.executable, str(Path(__file__).with_name("Test-Wlx.py")),
                        "--plugin", str(destination / "TriplumPDF.wlx64")], check=True, timeout=60)
    print("Total Commander installer package verified.")


if __name__ == "__main__":
    main()
