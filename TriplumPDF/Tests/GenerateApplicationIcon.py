from pathlib import Path
import shutil
import subprocess
import tempfile

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
INKSCAPE = shutil.which("inkscape.com") or r"C:\Program Files\Inkscape\bin\inkscape.com"
with tempfile.TemporaryDirectory() as temporary:
    png = Path(temporary) / "application.png"
    subprocess.run([INKSCAPE, str(ROOT / "Images" / "Application.svg"),
                    "--export-width=1024", f"--export-filename={png}"],
                   check=True, capture_output=True)
    with Image.open(png) as source:
        image = source.convert("RGBA")
        for name, size in [("Application.png", 256), ("Logo150.png", 150), ("Logo44.png", 44)]:
            image.resize((size, size), Image.Resampling.LANCZOS).save(ROOT / "Images" / name)
        image.resize((256, 256), Image.Resampling.LANCZOS).save(
            ROOT / "Images" / "Application.ico",
            sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
