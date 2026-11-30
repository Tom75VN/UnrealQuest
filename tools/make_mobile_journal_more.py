"""Extract the active mobile journal ellipsis button from its reference image.

Usage:
    python tools/make_mobile_journal_more.py C:/path/to/more-active.png

Writes a 128px RLE TGA with a 95x96 visible box, matching the journal's
`More_Active` geometry.  Everything outside the round control is alpha 0.
"""

import os
import sys

from PIL import Image


OUTPUT = os.path.join("media", "Textures", "QuestLog", "Mobile",
                      "UQ_Journal_More_Active.tga")
CANVAS = (128, 128)
ART = (95, 96)


def alpha_for_circle(x, y):
    # The crop's circular control is centred at (47.5, 48).  Preserve the
    # dark, opaque button interior while feathering only its exterior shadow.
    dx = x - 47.5
    dy = y - 48
    distance = (dx * dx + dy * dy) ** 0.5
    return max(0, min(255, int((47 - distance) * 255 / 5)))


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: python tools/make_mobile_journal_more.py <reference.png>")
    source = Image.open(sys.argv[1]).convert("RGBA")
    if source.size != (106, 96):
        sys.exit("expected the supplied 106x96 active More reference")
    # This is the tight visual button box; it excludes the screenshot's black
    # surrounding area and is resized only to the established art dimensions.
    button = source.crop((7, 0, 101, 96)).resize(ART, Image.LANCZOS)
    result = Image.new("RGBA", CANVAS, (0, 0, 0, 0))
    for y in range(ART[1]):
        for x in range(ART[0]):
            red, green, blue, _ = button.getpixel((x, y))
            result.putpixel((x, y), (red, green, blue, alpha_for_circle(x, y)))
    os.makedirs(os.path.dirname(OUTPUT), exist_ok=True)
    result.save(OUTPUT, format="TGA", compression="tga_rle")
    with open(OUTPUT, "rb") as handle:
        header = handle.read(18)
    if len(header) != 18 or header[2] != 10 or header[16] != 32:
        raise ValueError("not a 32-bit RLE TGA: " + OUTPUT)
    print(OUTPUT)


if __name__ == "__main__":
    main()
