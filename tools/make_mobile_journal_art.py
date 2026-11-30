"""Builds media/Textures/QuestLog/Mobile, the mobile quest journal's art.

Every file is copied byte-for-byte from pandaQuest's
media/Textures/Mobile/Journal (32-bit RLE type-10 TGAs, the client's proven
addon encoding), renamed PQ_Mobile_Journal_ -> UQ_Journal_, except the
pieces in SKIP: the quest page draws per-zone art instead
(tools/make_journal_zone_art.py), the control slices are checked-in rebuilds
with transparent outer backgrounds, and Close / Section_Collapse are replaced
by shared sheets (Client.MOBILE_JOURNAL.SHARED). The frame keeps its imported
rim but clears the corners' unused inner quarters and the side rails' stray
inner strips, so the panel fill meets the curved corners cleanly. The tab,
selected row and objective card slices are cut to their rim's outline, leaving
the backing outside it transparent. Geometry
(art box inside each power-of-two canvas) is in that folder's TEXTURE_LAYOUT.md
and mirrored in Client.MOBILE_JOURNAL (Compatibility/ClientAPI.lua).

    python tools/make_mobile_journal_art.py
"""

import glob
import os
import shutil
import sys

from PIL import Image, ImageChops, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_mobile_tracker_art import write_tga_rle  # noqa: E402

SOURCE = os.environ.get(
    "UQ_MOBILE_JOURNAL_SOURCE",
    "C:/Games/Wow-Octo/Interface/AddOns/pandaQuest/media/Textures/Mobile/Journal",
)
OUTPUT = os.path.join("media", "Textures", "QuestLog", "Mobile")
PREFIX = "PQ_Mobile_Journal_"
SKIP = (
    "Backdrop.tga",
    "Button_Gold_L.tga",
    "Button_Gold_M.tga",
    "Button_Gold_R.tga",
    "Button_Dark_L.tga",
    "Button_Dark_M.tga",
    "Button_Dark_R.tga",
    "Header_Background.tga",
    "Header_Emblem.tga",
    "Status_Green_L.tga",
    "Status_Green_M.tga",
    "Status_Green_R.tga",
    "Section_L.tga",
    "Section_M.tga",
    "Section_R.tga",
    "Close.tga",
    "Section_Collapse.tga",
)

# The edge art is 32 pixels deep. Each 64px corner needs the two edge halves,
# but its panel-facing quarter must reveal the panel's own fill rather than the
# imported corner's slightly different opaque backing. The side rails' inner
# four pixels are an unrelated gold line that otherwise begins below the curve.
FRAME_CUTOUTS = {
    "Frame_TL.tga": (32, 32, 64, 64),
    "Frame_TR.tga": (0, 32, 32, 64),
    "Frame_BL.tga": (32, 0, 64, 32),
    "Frame_BR.tga": (0, 0, 32, 32),
    "Frame_L.tga": (28, 0, 32, 256),
    "Frame_R.tga": (0, 0, 4, 256),
}


# Each rim's outer edge, per slice, in source pixels. A side reaching past the
# canvas has no edge in that slice. Rounded rims are (box, corner radius),
# chamfered tab rims are polygons.
OUTLINES = {
    "Objective_L.tga": ((1.6, 1.6, 64.0, 80.3), 16.0),
    "Objective_M.tga": ((-32.0, 1.6, 64.0, 80.3), 16.0),
    "Objective_R.tga": ((-32.0, 1.6, 25.3, 80.3), 16.0),
    "Row_Selected_L.tga": ((0.8, 0.6, 64.0, 79.4), 13.0),
    "Row_Selected_M.tga": ((-32.0, 0.6, 64.0, 79.4), 13.0),
    "Row_Selected_R.tga": ((-32.0, 0.6, 31.2, 79.4), 13.0),
    "Tab_Normal_L.tga": (
        (11.5, 1.5), (64, 1.5), (64, 57.6), (11.6, 57.6), (1.5, 47.5),
        (1.5, 11.5)),
    "Tab_Normal_M.tga": ((-32, 1.5), (64, 1.5), (64, 57.6), (-32, 57.6)),
    "Tab_Normal_R.tga": (
        (-32, 1.5), (21.5, 1.5), (30.3, 10.3), (30.3, 47.7), (20.4, 57.6),
        (-32, 57.6)),
    "Tab_Selected_L.tga": (
        (11, 1), (64, 1), (64, 59), (11, 59), (1.1, 49.1), (1.1, 10.9)),
    "Tab_Selected_M.tga": ((-32, 1), (64, 1), (64, 59), (-32, 59)),
    "Tab_Selected_R.tga": (
        (-32, 1), (22, 1), (30.9, 9.9), (30.9, 49.1), (21, 59), (-32, 59)),
}
SUPERSAMPLE = 8


def cut_outline(image, outline):
    """Multiplies the alpha by an antialiased rim outline."""
    size = (image.width * SUPERSAMPLE, image.height * SUPERSAMPLE)
    mask = Image.new("L", size, 0)
    draw = ImageDraw.Draw(mask)
    if len(outline) == 2:
        box, radius = outline
        draw.rounded_rectangle(
            [round(value * SUPERSAMPLE) for value in box],
            radius=round(radius * SUPERSAMPLE), fill=255)
    else:
        draw.polygon(
            [(round(x * SUPERSAMPLE), round(y * SUPERSAMPLE))
             for x, y in outline], fill=255)
    mask = mask.resize(image.size, Image.BOX)
    image.putalpha(ImageChops.multiply(image.getchannel("A"), mask))


def write_art(source, target, name):
    cutout = FRAME_CUTOUTS.get(name)
    outline = OUTLINES.get(name)
    if not cutout and not outline:
        shutil.copyfile(source, target)
        return
    image = Image.open(source).convert("RGBA")
    if cutout:
        image.paste((0, 0, 0, 0), cutout)
    if outline:
        cut_outline(image, outline)
    write_tga_rle(image, target)


def main():
    if not os.path.isdir(SOURCE):
        sys.exit("missing source folder: " + SOURCE)
    os.makedirs(OUTPUT, exist_ok=True)
    written = 0
    for source in sorted(glob.glob(os.path.join(SOURCE, PREFIX + "*.tga"))):
        with open(source, "rb") as handle:
            header = handle.read(18)
        if len(header) != 18 or header[2] != 10 or header[16] != 32:
            raise ValueError(source + " is not a 32-bit RLE TGA")
        name = os.path.basename(source)[len(PREFIX):]
        if name in SKIP:
            continue
        write_art(source, os.path.join(OUTPUT, "UQ_Journal_" + name), name)
        written = written + 1
    print("wrote %d files to %s" % (written, OUTPUT))


if __name__ == "__main__":
    main()
