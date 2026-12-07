"""Make the nameplate objective icons: a sword for a creature to kill, a bag
for an item to loot from it (World/NameplateQuestIcon.lua).

Usage:
    python tools/make_nameplate_objective_icons.py

Sources are the 130x130 captures kept in media/Textures/Nameplate/#src. The bag
capture carries a cream corner marker in its top-left; only the largest opaque
shape of each capture is kept, which drops it. Each icon is cropped to its
visible box, scaled to fit, and centred on a 64x64 transparent canvas in the
proven 32-bit RLE TGA form.
"""

import os

from PIL import Image


FOLDER = os.path.join("media", "Textures", "Nameplate")
CANVAS = 64
PADDING = 2


def largest_shape(image):
    """Clear every opaque pixel outside the largest 8-connected shape."""
    width, height = image.size
    pixels = image.load()
    seen = [[False] * width for _ in range(height)]
    best = []
    for start_y in range(height):
        for start_x in range(width):
            if seen[start_y][start_x] or pixels[start_x, start_y][3] == 0:
                continue
            shape = []
            stack = [(start_x, start_y)]
            seen[start_y][start_x] = True
            while stack:
                x, y = stack.pop()
                shape.append((x, y))
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < width and 0 <= ny < height \
                                and not seen[ny][nx] and pixels[nx, ny][3] > 0:
                            seen[ny][nx] = True
                            stack.append((nx, ny))
            if len(shape) > len(best):
                best = shape
    keep = Image.new("L", image.size, 0)
    keep_pixels = keep.load()
    for x, y in best:
        keep_pixels[x, y] = 255
    result = Image.new("RGBA", image.size, (0, 0, 0, 0))
    result.paste(image, (0, 0), keep)
    return result


def make(source_name, output_name):
    source = Image.open(os.path.join(FOLDER, "#src", source_name)).convert("RGBA")
    shape = largest_shape(source)
    shape = shape.crop(shape.getbbox())
    room = CANVAS - 2 * PADDING
    scale = min(room / shape.width, room / shape.height)
    size = (max(1, round(shape.width * scale)), max(1, round(shape.height * scale)))
    shape = shape.resize(size, Image.LANCZOS)
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    canvas.paste(shape, ((CANVAS - size[0]) // 2, (CANVAS - size[1]) // 2), shape)
    canvas.save(os.path.join(FOLDER, output_name), format="TGA", compression="tga_rle")


def main():
    make("UQ_Plate_Kill_Source.png", "UQ_Plate_Kill.tga")
    make("UQ_Plate_Loot_Source.png", "UQ_Plate_Loot.tga")


if __name__ == "__main__":
    main()
