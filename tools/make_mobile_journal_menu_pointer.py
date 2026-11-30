"""Draw the mobile journal overflow-menu pointer.

Usage:
    python tools/make_mobile_journal_menu_pointer.py

A 64px canvas: a dark downward triangle, its base on row 8 (placed on the menu
rim's gold line) and its apex on row 34, with the two slanted sides in the
rim's gold. The rectangular rim is the journal's existing nine-slice.
"""

import os

from PIL import Image, ImageDraw


OUTPUT = os.path.join("media", "Textures", "QuestLog", "Mobile",
                      "UQ_Journal_Menu_Pointer.tga")
SCALE = 8
BASE, APEX, LEFT, RIGHT, MIDDLE = 8, 34, 8, 56, 32


def points(values):
    return [(x * SCALE, y * SCALE) for x, y in values]


def main():
    image = Image.new("RGBA", (64 * SCALE, 64 * SCALE), (18, 15, 11, 0))
    draw = ImageDraw.Draw(image)
    # The fill starts above the base so it opens the rim's gold line.
    draw.polygon(points(((LEFT, BASE - 1), (RIGHT, BASE - 1), (MIDDLE, APEX))),
                 fill=(18, 15, 11, 255))
    side = points(((LEFT, BASE), (MIDDLE, APEX), (RIGHT, BASE)))
    draw.line(side, fill=(121, 91, 47, 255), width=4 * SCALE, joint="curve")
    draw.line(side, fill=(232, 183, 100, 255), width=2 * SCALE, joint="curve")
    result = image.resize((64, 64), Image.LANCZOS)
    os.makedirs(os.path.dirname(OUTPUT), exist_ok=True)
    result.save(OUTPUT, format="TGA", compression="tga_rle")
    with open(OUTPUT, "rb") as handle:
        header = handle.read(18)
    if len(header) != 18 or header[2] != 10 or header[16] != 32:
        raise ValueError("not a 32-bit RLE TGA: " + OUTPUT)
    print(OUTPUT)


if __name__ == "__main__":
    main()
