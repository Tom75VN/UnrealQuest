"""Make the mobile journal menu icons.

Usage:
    python tools/make_mobile_journal_menu_icons.py [C:/path/to/mobile-menu.png]

The warm-gold share bubble is drawn here. The red abandon bin is rewritten only
when the 356x274 reference capture is given, isolated from its on-screen glyph.
Both sit on the client's standard 64x64 transparent canvas in the proven 32-bit
RLE TGA form.
"""

import os
import sys

from PIL import Image, ImageDraw


OUTPUT = os.path.join("media", "Textures", "QuestLog", "Mobile")
CANVAS = 64


def clamp(value):
    return max(0, min(255, int(value)))


def icon(source, box, colour, alpha_for_pixel):
    """Make one transparent 64px glyph from a tight screenshot crop."""
    crop = source.crop(box).convert("RGB")
    result = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    pixels = crop.load()
    for y in range(crop.height):
        for x in range(crop.width):
            alpha = alpha_for_pixel(*pixels[x, y])
            if alpha:
                result.putpixel((x + (CANVAS - crop.width) // 2,
                                 y + (CANVAS - crop.height) // 2),
                                (colour[0], colour[1], colour[2], alpha))
    return result


def share_bubble():
    """The solid cream-gold speech bubble with three text lines."""
    scale = 8
    image = Image.new("RGBA", (CANVAS * scale, CANVAS * scale), (255, 218, 143, 0))
    draw = ImageDraw.Draw(image)

    def box(*values):
        return [value * scale for value in values]

    cream = (255, 218, 143, 255)
    ink = (58, 42, 20, 255)
    draw.rounded_rectangle(box(10, 13, 54, 45), radius=5 * scale, fill=cream)
    draw.polygon([(x * scale, y * scale) for x, y in ((18, 43), (31, 43), (18, 54))],
                 fill=cream)
    for top, right in ((20, 47), (27, 47), (34, 39)):
        draw.rounded_rectangle(box(17, top, right, top + 3.5), radius=scale, fill=ink)
    return image.resize((CANVAS, CANVAS), Image.LANCZOS)


def red_alpha(red, green, blue):
    # The abandon bin is the only saturated red within this tight crop.
    return clamp(((red - green) - 24) * 255 / 150)


def write_tga(image, name):
    path = os.path.join(OUTPUT, "UQ_Journal_" + name + ".tga")
    image.save(path, format="TGA", compression="tga_rle")
    with open(path, "rb") as handle:
        header = handle.read(18)
    if len(header) != 18 or header[2] != 10 or header[16] != 32:
        raise ValueError("not a 32-bit RLE TGA: " + path)
    print(path)


def main():
    os.makedirs(OUTPUT, exist_ok=True)
    write_tga(share_bubble(), "Menu_Share")
    if len(sys.argv) == 1:
        return
    if len(sys.argv) != 2:
        sys.exit("usage: python tools/make_mobile_journal_menu_icons.py [reference.png]")
    source = Image.open(sys.argv[1]).convert("RGBA")
    if source.size != (356, 274):
        sys.exit("expected the supplied 356x274 mobile journal reference")
    # Tight bounds around the bin in that reference image.
    abandon = icon(source, (48, 94, 93, 138), (239, 77, 67), red_alpha)
    write_tga(abandon, "Menu_Abandon")


if __name__ == "__main__":
    main()
