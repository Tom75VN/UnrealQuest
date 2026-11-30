"""Draw the mobile journal's header-art bottom fade.

Usage:
    python tools/make_mobile_journal_art_fade.py

A 16x64 canvas in the quest page's own dark (the Content_Tile's average):
alpha eases from 0 at the top to opaque on row 61 and stays so on row 62. The
art box is rows 0-61 (Client.MOBILE_JOURNAL.PIECES.Art_Fade); row 63 is
transparent so bilinear wrapping cannot draw a line above the fade.
"""

import os

from PIL import Image


FOLDER = os.path.join("media", "Textures", "QuestLog", "Mobile")
OUTPUT = os.path.join(FOLDER, "UQ_Journal_Art_Fade.tga")
TILE = os.path.join(FOLDER, "UQ_Journal_Content_Tile.tga")
WIDTH, HEIGHT, ART = 16, 64, 62


def main():
    color = Image.open(TILE).convert("RGB").resize((1, 1), Image.BOX).getpixel((0, 0))
    image = Image.new("RGBA", (WIDTH, HEIGHT), color + (0,))
    for row in range(ART + 1):
        t = min(row / (ART - 1.0), 1.0)
        alpha = int(round(255 * t * t * (3 - 2 * t)))
        for column in range(WIDTH):
            image.putpixel((column, row), color + (alpha,))
    image.save(OUTPUT, format="TGA", compression="tga_rle")
    with open(OUTPUT, "rb") as handle:
        header = handle.read(18)
    if len(header) != 18 or header[2] != 10 or header[16] != 32:
        raise ValueError("not a 32-bit RLE TGA: " + OUTPUT)
    print(OUTPUT, color)


if __name__ == "__main__":
    main()
