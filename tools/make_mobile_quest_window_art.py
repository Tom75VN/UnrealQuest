"""Builds UQ_Mobile_QuestWindow_*, the nine-slice frame of the mobile quest
reward card (Client.SetMobileRewardCard): the border of the client's own mobile
quest window.

That border has no texture path an addon can name, so it is cut from a
2560x1440 capture of the window (#src/UQ_Mobile_QuestWindow_Source.png, the
window's bottom-left part, taken at SOURCE_ORIGIN). The bottom-left corner is
the only one the window draws unobstructed (portrait top-left, close button
top-right), so the other three are its mirror images; each edge is one clean
row or column of the rim, repeated.

    python tools/make_mobile_quest_window_art.py
"""

import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_mobile_tracker_art import write_tga_rle  # noqa: E402

OUTPUT = os.path.join("media", "Textures", "Tracker", "Mobile")
SOURCE = os.path.join(OUTPUT, "#src", "UQ_Mobile_QuestWindow_Source.png")
SOURCE_ORIGIN = (700, 840)
# Screen coordinates of the capture: the window's outer left and bottom edges.
LEFT, BOTTOM = 720, 1315
# Corner and edge depth in capture pixels, and the outer corner's radius.
DEPTH, RADIUS = 48, 17
# Past the rim everything becomes FILL, faded in over FADE pixels.
RIM, FADE = 11, 6
FILL = (22, 20, 18)
# A row and a column where only the rim and the fill cross the edge bands.
CLEAN_ROW, CLEAN_COLUMN = 880, 1279
SLICE, CENTER = 64, 32


def filled(image, depth_of):
    pixels = image.load()
    for y in range(image.height):
        for x in range(image.width):
            t = min(1.0, max(0.0, (depth_of(x, y) - RIM) / float(FADE)))
            old = pixels[x, y]
            pixels[x, y] = tuple(
                int(old[i] * (1 - t) + FILL[i] * t + 0.5) for i in range(3)) + (old[3],)
    return image


def corner_depth(x, y):
    """Distance in from the rounded outer edge of the bottom-left corner."""
    dx, dy = x + 0.5, DEPTH - y - 0.5
    if dx < RADIUS and dy < RADIUS:
        return RADIUS - ((RADIUS - dx) ** 2 + (RADIUS - dy) ** 2) ** 0.5
    return min(dx, dy)


def main():
    source = Image.open(SOURCE).convert("RGBA")
    ox, oy = SOURCE_ORIGIN

    def crop(x0, y0, x1, y1):
        return source.crop((x0 - ox, y0 - oy, x1 - ox, y1 - oy))

    corner = crop(LEFT, BOTTOM - DEPTH, LEFT + DEPTH, BOTTOM)
    corner = filled(corner, corner_depth)
    scale = 4
    mask = Image.new("L", (DEPTH * scale, DEPTH * scale), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, -RADIUS * scale * 4, DEPTH * scale * 4, DEPTH * scale - 1),
        RADIUS * scale, fill=255)
    corner.putalpha(mask.resize((DEPTH, DEPTH), Image.LANCZOS))

    left = crop(LEFT, CLEAN_ROW, LEFT + DEPTH, CLEAN_ROW + 1).resize((DEPTH, DEPTH))
    left = filled(left, lambda x, y: x + 0.5)
    bottom = crop(CLEAN_COLUMN, BOTTOM - DEPTH, CLEAN_COLUMN + 1, BOTTOM).resize((DEPTH, DEPTH))
    bottom = filled(bottom, lambda x, y: DEPTH - y - 0.5)

    flip_x, flip_y = Image.FLIP_LEFT_RIGHT, Image.FLIP_TOP_BOTTOM
    slices = {
        "BL": corner,
        "BR": corner.transpose(flip_x),
        "TL": corner.transpose(flip_y),
        "TR": corner.transpose(flip_x).transpose(flip_y),
        "L": left,
        "R": left.transpose(flip_x),
        "B": bottom,
        "T": bottom.transpose(flip_y),
    }
    for name, image in slices.items():
        image = image.convert("RGBa").resize((SLICE, SLICE), Image.LANCZOS).convert("RGBA")
        write_tga_rle(image, os.path.join(OUTPUT, "UQ_Mobile_QuestWindow_" + name + ".tga"))
    write_tga_rle(Image.new("RGBA", (CENTER, CENTER), FILL + (255,)),
                  os.path.join(OUTPUT, "UQ_Mobile_QuestWindow_C.tga"))


if __name__ == "__main__":
    main()
