"""Builds the mobile quest tracker's HD nine-slice frame, UQ_Mobile_Frame_*,
and the header's divider, UQ_Mobile_Title_Divider.

Source: the bronze rounded frame supplied for the tracker (user request
2026-11-29), kept as media/Textures/Tracker/Mobile/#src/UQ_Mobile_Frame_Source.png
(1254x1254 RGBA: bronze rim, dark inner shadow fading to a transparent
centre).

The panel stays opaque (the see-through tracker was a user report,
2026-11-29), so the inside of the rim is filled with the panel colour before
the frame is laid over it; outside the rounded rim stays transparent. The
source's black inner shadow is painted over with that colour too (it drew a
black band inside the rim, user report 2026-11-29).

The corner and the edges' depth is SLICE_SOURCE pixels of the source (the
corner's rounding and shadow end ~200 px in), scaled to SLICE pixels. Every
file is a 32-bit RLE type-10 TGA (the client's proven addon encoding), resized
premultiplied so the rim's soft outer edge does not fringe.

The divider is the rim in miniature (user request 2026-11-29: the old
pandaQuest grey strip ran hard into the rim): a dark groove, the rim's bright
band and its bronze, a shadow under it, in the rim's own colours sampled from
the source's top edge. It brightens toward the middle and fades out at both
ends, so it never meets the rim.

    python tools/make_mobile_frame_art.py
"""

import os
import sys

import numpy
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_mobile_tracker_art import write_tga_rle  # noqa: E402

OUTPUT = os.path.join("media", "Textures", "Tracker", "Mobile")
SOURCE = os.environ.get(
    "UQ_MOBILE_FRAME_SOURCE",
    os.path.join(OUTPUT, "#src", "UQ_Mobile_Frame_Source.png"),
)
# The old pandaQuest centre's colour, so the tracker keeps its tone.
FILL = (31, 34, 36, 255)
# The bronze rim ends 60-65 source px in. The shadow flood crosses pixels
# under FLOOD_LUMA (the rim's bright band is above it) and then grows
# EDGE_GROW px; there luminance under SHADOW_LUMA is shadow, over RIM_LUMA rim.
FLOOD_LUMA = 50
EDGE_GROW = 3
SHADOW_LUMA = 30
RIM_LUMA = 55
SLICE_SOURCE = 220
SLICE = 128
CENTER = 32
# The divider: DIVIDER_SIZE pixels, drawn at half that height. Each band is
# (rgb, alpha) from top to bottom; the rim's colours at source y 42 (groove),
# 27 (bright band) and 15 (bronze). Its ends fade over DIVIDER_FADE of the
# width, and its bright band dims to DIVIDER_DIM at the ends.
DIVIDER_SIZE = (512, 8)
DIVIDER_BANDS = [
    ((10, 11, 12), 0.55),
    ((42, 38, 32), 0.95),
    ((201, 186, 170), 1.0),
    ((175, 159, 144), 1.0),
    ((130, 118, 104), 1.0),
    ((54, 48, 41), 0.95),
    ((10, 11, 12), 0.6),
    ((10, 11, 12), 0.25),
]
DIVIDER_BRIGHT = (2, 3)
DIVIDER_FADE = 0.32
DIVIDER_DIM = 0.6


def filled(frame):
    """The frame over an opaque fill everywhere inside its outer rim."""
    alpha = frame.getchannel("A").point(lambda value: 255 if value >= 128 else 0)
    # Flood the transparent outside from the four corners; the rest is inside.
    outside = alpha.copy()
    width, height = outside.size
    for corner in ((0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1)):
        if outside.getpixel(corner) == 0:
            ImageDraw.floodfill(outside, corner, 128)
    inside = outside.point(lambda value: 0 if value == 128 else 255)
    base = Image.new("RGBA", frame.size, (0, 0, 0, 0))
    base.paste(Image.new("RGBA", frame.size, FILL), (0, 0), inside)
    composite = Image.alpha_composite(base, frame)
    return cleaned(composite, inside)


def cleaned(composite, inside):
    """Paints the source's black inner shadow over with the fill.

    The shadow is every pixel darker than the bronze reachable from the
    centre without crossing the rim (the rim's own dark groove lies beyond
    its bright band, so it is never reached), grown a little to take the
    rim's anti-aliased inner edge. There a pixel is blended toward FILL by
    its luminance, so that edge stays smooth.
    """
    pixels = numpy.asarray(composite).astype(numpy.float32)
    luminance = pixels[..., 0] * 0.299 + pixels[..., 1] * 0.587 + pixels[..., 2] * 0.114
    dark = (luminance < FLOOD_LUMA) & (numpy.asarray(inside) > 0)
    # A copy: fromarray shares numpy's read-only buffer, which floodfill
    # leaves untouched without a word.
    reach = Image.fromarray((dark * 255).astype(numpy.uint8), "L").copy()
    width, height = reach.size
    ImageDraw.floodfill(reach, (width // 2, height // 2), 128)
    inner = reach.point(lambda value: 255 if value == 128 else 0)
    for _ in range(EDGE_GROW):
        inner = inner.filter(ImageFilter.MaxFilter(3))
    bronze = numpy.clip((luminance - SHADOW_LUMA) / (RIM_LUMA - SHADOW_LUMA), 0, 1)
    weight = (1 - bronze) * (numpy.asarray(inner) > 0)
    fill = numpy.array(FILL, dtype=numpy.float32)
    pixels = pixels * (1 - weight[..., None]) + fill * weight[..., None]
    return Image.fromarray(numpy.clip(pixels + 0.5, 0, 255).astype(numpy.uint8), "RGBA")


def resize(image, size):
    return image.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def divider():
    """The header's engraved rule, faded at both ends."""
    width, height = DIVIDER_SIZE
    position = (numpy.arange(width) + 0.5) / width
    # 0 at the ends, 1 from DIVIDER_FADE in, smoothstepped.
    edge = numpy.clip(numpy.minimum(position, 1 - position) / DIVIDER_FADE, 0, 1)
    edge = edge * edge * (3 - 2 * edge)
    centre = 1 - numpy.abs(position - 0.5) * 2
    pixels = numpy.zeros((height, width, 4), dtype=numpy.float32)
    for row, (rgb, alpha) in enumerate(DIVIDER_BANDS):
        colour = numpy.array(rgb, dtype=numpy.float32)[None, :].repeat(width, 0)
        if row in DIVIDER_BRIGHT:
            colour = colour * (DIVIDER_DIM + (1 - DIVIDER_DIM) * centre)[:, None]
        pixels[row, :, :3] = colour
        pixels[row, :, 3] = 255 * alpha * edge
    return Image.fromarray(numpy.clip(pixels + 0.5, 0, 255).astype(numpy.uint8), "RGBA")


def main():
    if not os.path.isfile(SOURCE):
        sys.exit("missing source image: " + SOURCE)
    frame = filled(Image.open(SOURCE).convert("RGBA"))
    width, height = frame.size
    side = round(width * SLICE / SLICE_SOURCE)
    frame = resize(frame, (side, round(height * SLICE / SLICE_SOURCE)))
    width, height = frame.size
    middle_x = (width - SLICE) // 2
    middle_y = (height - SLICE) // 2
    boxes = {
        "TL": (0, 0, SLICE, SLICE),
        "T": (middle_x, 0, middle_x + SLICE, SLICE),
        "TR": (width - SLICE, 0, width, SLICE),
        "L": (0, middle_y, SLICE, middle_y + SLICE),
        "R": (width - SLICE, middle_y, width, middle_y + SLICE),
        "BL": (0, height - SLICE, SLICE, height),
        "B": (middle_x, height - SLICE, middle_x + SLICE, height),
        "BR": (width - SLICE, height - SLICE, width, height),
    }
    os.makedirs(OUTPUT, exist_ok=True)
    for name, box in boxes.items():
        target = os.path.join(OUTPUT, "UQ_Mobile_Frame_" + name + ".tga")
        write_tga_rle(frame.crop(box), target)
        print("wrote", target)
    target = os.path.join(OUTPUT, "UQ_Mobile_Frame_C.tga")
    write_tga_rle(Image.new("RGBA", (CENTER, CENTER), FILL), target)
    print("wrote", target)
    target = os.path.join(OUTPUT, "UQ_Mobile_Title_Divider.tga")
    write_tga_rle(divider(), target)
    print("wrote", target)


if __name__ == "__main__":
    main()
