"""Regenerate synthetic PDF fixtures. Requires reportlab."""
from pathlib import Path
from io import BytesIO

from PIL import Image, ImageDraw
from reportlab.lib.utils import ImageReader
from reportlab.lib.pdfencrypt import StandardEncryption
from reportlab.pdfgen import canvas

ROOT = Path(__file__).resolve().parent


def create(name, pages=1, text=True, encrypted=False):
    encryption = StandardEncryption("fixture", ownerPassword="fixture-owner", strength=128) if encrypted else None
    pdf = canvas.Canvas(str(ROOT / name), pagesize=(612, 792), invariant=1, encrypt=encryption)
    for page in range(pages):
        if text:
            pdf.setFont("Helvetica", 18)
            pdf.drawString(50, 730, f"TriplumPDF search sample page {page + 1}")
            pdf.drawString(50, 700, "Second search sample on this page")
        else:
            image = Image.new("RGB", (400, 200), "white")
            ImageDraw.Draw(image).rectangle((10, 10, 390, 190), fill="navy")
            data = BytesIO()
            image.save(data, format="PNG")
            data.seek(0)
            pdf.drawImage(ImageReader(data), 50, 500, 400, 200)
        pdf.showPage()
    pdf.save()


if __name__ == "__main__":
    create("encrypted.pdf", encrypted=True)
    create("image-only.pdf", text=False)
    create("large.pdf", pages=100)
