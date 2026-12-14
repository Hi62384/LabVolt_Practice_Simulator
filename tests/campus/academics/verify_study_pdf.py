"""Open the exported PDFs using a real PDF parser and inspect rendered content."""
import pathlib
import sys
import fitz

root = pathlib.Path(sys.argv[1])
def pixel(page, x, y):
    p = page.get_pixmap(matrix=fitz.Matrix(780 / page.rect.width, 1100 / page.rect.height), alpha=False)
    return p.pixel(round(x * (p.width - 1)), round(y * (p.height - 1)))

with fitz.open(root / "notebook.pdf") as pdf:
    assert len(pdf) == 2, len(pdf)
    a, b = pdf[0], pdf[1]
    red = pixel(a, .5, .2)
    blue = pixel(b, .5, .7)
    assert red[0] > 170 and red[1] < 100 and red[2] < 100, red
    assert blue[2] > 170 and blue[0] < 100 and blue[1] < 100, blue
    # Typed note must render dark pixels in its expected region, not just strokes.
    pix = a.get_pixmap(matrix=fitz.Matrix(780 / a.rect.width, 1100 / a.rect.height), alpha=False)
    dark = sum(max(pix.pixel(x, y)[:3]) < 90 for y in range(450, 570, 2) for x in range(150, 600, 2))
    assert dark > 50, dark
    equation_dark = sum(max(pix.pixel(x, y)[:3]) < 90 for y in range(690, 840, 2) for x in range(170, 330, 2))
    assert equation_dark > 25, equation_dark
    # The second hybrid page has a vertical grid line where page one does not.
    grid = pixel(b, 12 / 780, .45)
    lined = pixel(a, 12 / 780, .45)
    assert sum(grid) + 20 < sum(lined), (grid, lined)
    assert all(abs(page.rect.width / page.rect.height - 780 / 1100) < .001 for page in pdf)
with fitz.open(root / "document.pdf") as pdf:
    assert len(pdf) == 1
    yellow = pixel(pdf[0], .5, .2)
    green = pixel(pdf[0], .5, .5)
    assert yellow[0] > 190 and yellow[1] > 170 and yellow[2] < 150, yellow
    assert green[1] > 170 and green[0] < 110 and green[2] < 110, green
with fitz.open(root / "guarded.pdf") as pdf:
    assert len(pdf) == 1 and pixel(pdf[0], .5, .5)[0] > 200
print("STUDY_PDF_CONTENT PASS")
