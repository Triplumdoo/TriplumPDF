from pathlib import Path
import shutil
import subprocess
import tempfile

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
INKSCAPE = shutil.which("inkscape.com") or r"C:\Program Files\Inkscape\bin\inkscape.com"

with tempfile.TemporaryDirectory() as temporary:
    png = Path(temporary) / "document.png"
    subprocess.run(
        [INKSCAPE, str(ROOT / "Images" / "PdfDocument.svg"),
         "--export-width=1024", f"--export-filename={png}"],
        check=True, capture_output=True,
    )
    with Image.open(png) as image:
        image = image.convert("RGBA")
        size = max(image.size)
        square = Image.new("RGBA", (size, size))
        square.paste(image, ((size - image.width) // 2, (size - image.height) // 2))
        square.save(ROOT / "Images" / "PdfDocument.ico",
                    sizes=[(16, 16), (24, 24), (32, 32), (48, 48),
                           (64, 64), (128, 128), (256, 256)])
