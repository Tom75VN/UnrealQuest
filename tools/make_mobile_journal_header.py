"""Build the mobile journal's header: the 2048x128 band and the book emblem.

The generator source is a wide neutral material image.  The journal renders it
once across the full header, avoiding the visibly repeated small-tile pattern
of the imported 256-pixel header.  Only the imported header's rail lines are
laid back over it, so the material fills the whole space between them.  The
imported emblem loses its square backing, so the band's rails run on up to the
medallion.

    python tools/make_mobile_journal_header.py
"""

import os

from PIL import Image, ImageChops, ImageDraw


ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "media", "Textures", "QuestLog", "Mobile")
SOURCE = os.path.join(ART, "#src", "UQ_Journal_Header_Background_Source.png")
RAIL_SOURCE = os.path.join(ART, "#src", "UQ_Journal_Header_Left_Source.tga")
EMBLEM_SOURCE = os.path.join(ART, "#src", "UQ_Journal_Header_Emblem_Source.tga")
TARGET = os.path.join(ART, "UQ_Journal_Header_Background.tga")
EMBLEM_TARGET = os.path.join(ART, "UQ_Journal_Header_Emblem.tga")
SIZE = (2048, 128)
# Source rows of the top gold line with its shadow, and of the bottom rails.
RAIL_BANDS = ((0, 5), (86, 94))
# The emblem's art pixels that stay: the medallion's outer ring (an ellipse),
# its right-hand point, and left of RING_CENTER_X the bracket plate down to
# the plate's bottom edge.
RING_BOX = (17, 0, 131, 110)
RING_POINT = ((126, 41), (140, 54), (126, 68))
RING_CENTER_X = 74
PLATE_BOTTOM = 101
SUPERSAMPLE = 8


def write_tga(image, target):
    image.save(target, format="TGA", compression="tga_rle")
    with open(target, "rb") as handle:
        header = handle.read(18)
    if len(header) != 18 or header[2] != 10 or header[16] != 32:
        raise ValueError("header texture is not a 32-bit RLE type-10 TGA: " + target)


def emblem_mask(size):
    mask = Image.new("L", (size[0] * SUPERSAMPLE, size[1] * SUPERSAMPLE), 0)
    draw = ImageDraw.Draw(mask)

    def scaled(values):
        return tuple(value * SUPERSAMPLE for value in values)

    draw.rectangle(scaled((0, 0, RING_CENTER_X, PLATE_BOTTOM)), fill=255)
    draw.ellipse(scaled(RING_BOX), fill=255)
    draw.polygon([scaled(point) for point in RING_POINT], fill=255)
    return mask.resize(size, Image.LANCZOS)


def main():
    image = Image.open(SOURCE).convert("RGBA")
    width, height = image.size
    crop_height = width * SIZE[1] // SIZE[0]
    if crop_height > height:
        crop_height = height
    top = (height - crop_height) // 2
    image = image.crop((0, top, width, top + crop_height)).resize(SIZE, Image.LANCZOS)

    rails = Image.open(RAIL_SOURCE).convert("RGBA").resize(SIZE, Image.LANCZOS)
    for top, bottom in RAIL_BANDS:
        image.alpha_composite(rails.crop((0, top, SIZE[0], bottom)), (0, top))
    write_tga(image, TARGET)

    emblem = Image.open(EMBLEM_SOURCE).convert("RGBA")
    emblem.putalpha(ImageChops.multiply(emblem.getchannel("A"), emblem_mask(emblem.size)))
    write_tga(emblem, EMBLEM_TARGET)
    print("%s: %dx%d" % (os.path.basename(TARGET), SIZE[0], SIZE[1]))
    print("%s: %dx%d" % (os.path.basename(EMBLEM_TARGET), emblem.width, emblem.height))


if __name__ == "__main__":
    main()
