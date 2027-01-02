"""Build media/Textures/Interface/uq-gold-frame.tga: the bevelled double line
around the boxes inside the dungeon quests window.

Source: UnrealHomefront's painted frames (textures/Masters/Frames.png, same
author), read-only. Two cells of CELL pixels, each a nine-slice with corners of
CORNER pixels, drawn at two pixels a unit (Client.Art.PANEL in
Compatibility/ClientAPI.lua holds the same numbers):

  left   the line, in grey: its gold is given back, or another colour, by a tint
  right  the plain shape under it, white, for the colour of the box

    py -3.10 -B tools/make_window_border.py [path to Frames.png]
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

from make_quest_poi_markers import write_tga_rle

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = "C:/Developement/unrealHomefront/textures/Masters/Frames.png"
TARGET = os.path.join(os.path.dirname(HERE), "media", "Textures", "Interface",
                      "uq-gold-frame.tga")
AREA = (830, 215, 1520, 595)    # around the bevelled frame alone
SCALE = 0.5                     # to two pixels a unit
CELL, CORNER, MARGIN = 64, 24, 1
SOLID = 200                     # fainter than this is the glow around the art
LINE = 19                       # how deep the double line goes, in the painting
UNDER = 5                       # how far under the line the box's colour starts


def slices(art):
    """`art`, scaled, as one cell: whole corners, edges averaged along themselves."""
    size = (round(art.width * SCALE), round(art.height * SCALE))
    art = art.convert("RGBa").resize(size, Image.LANCZOS)
    side, middle = CORNER - MARGIN, CELL - 2 * CORNER
    cell = Image.new("RGBa", (CELL, CELL), (0, 0, 0, 0))
    columns = ((0, side, MARGIN, side), (side, size[0] - side, CORNER, middle),
               (size[0] - side, size[0], CELL - CORNER, side))
    rows = ((0, side, MARGIN, side), (side, size[1] - side, CORNER, middle),
            (size[1] - side, size[1], CELL - CORNER, side))
    for left, right, x, wide in columns:
        for top, bottom, y, tall in rows:
            piece = art.crop((left, top, right, bottom))
            if wide == middle:
                piece = piece.resize((1, piece.height), Image.BOX)
            if tall == middle:
                piece = piece.resize((piece.width, 1), Image.BOX)
            cell.paste(piece.resize((wide, tall)), (x, y))
    # The painting's right side is less even than its left one.
    left = cell.crop((0, 0, CELL // 2, CELL))
    cell.paste(left.transpose(Image.FLIP_LEFT_RIGHT), (CELL // 2, 0))
    return cell.convert("RGBA")


def main():
    art = Image.open(sys.argv[1] if len(sys.argv) > 1 else SOURCE).convert("RGBA").crop(AREA)
    solid = art.getchannel("A").point(lambda a: 255 if a >= SOLID else 0)
    ImageDraw.floodfill(solid, (art.width // 2, art.height // 2), 128)
    shape = solid.point(lambda v: 255 if v == 128 else 0)
    box = shape.getbbox()
    art, shape = art.crop(box), shape.crop(box)

    def shrink(depth):
        framed = Image.new("L", (shape.width + 2, shape.height + 2), 0)
        framed.paste(shape, (1, 1))
        for _ in range(depth):
            # A square, then a cross: the slanted corners stay slanted.
            framed = framed.filter(ImageFilter.MinFilter(3)) if _ % 5 < 2 else cross(framed)
        return framed.crop((1, 1, shape.width + 1, shape.height + 1))

    def cross(image):
        result = image
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            result = ImageChops.darker(result, ImageChops.offset(image, dx, dy))
        return result

    red, green, blue = art.convert("RGB").split()
    grey = ImageChops.lighter(red, ImageChops.lighter(green, blue))
    line = Image.merge("RGBA", (grey, grey, grey, ImageChops.subtract(shape, shrink(LINE))))
    white = Image.new("L", art.size, 255)
    under = Image.merge("RGBA", (white, white, white, shrink(UNDER)))
    sheet = Image.new("RGBA", (2 * CELL, CELL), (0, 0, 0, 0))
    sheet.paste(slices(line), (0, 0))
    sheet.paste(slices(under), (CELL, 0))
    write_tga_rle(sheet, TARGET)
    print("wrote " + TARGET)


if __name__ == "__main__":
    main()
