"""Builds media/Textures/Tracker/Mobile, the mobile quest tracker's art.

The active-quest highlight, the quest card frame and the Open Journal button
with its two dividers are copied byte-for-byte from
pandaQuest's media/Textures/Mobile/Tracker (32-bit RLE type-10 TGAs, the
client's proven addon encoding), renamed PQ_ -> UQ_. The nine-slice frame
(UQ_Mobile_Frame_*) and the title divider are built by
tools/make_mobile_frame_art.py instead.

The dropdown arrow is also written in three directions (down, right, up),
each centred in its 32x32 cell: this client ignores the rotated eight-value
SetTexCoord form (textures.settexcoord_rotated_8_value_form_ignored), so a
turned arrow has to be its own file.

    python tools/make_mobile_tracker_art.py
"""

import os
import shutil
import sys

from PIL import Image

SOURCE = os.environ.get(
    "UQ_MOBILE_SOURCE",
    "C:/Games/Wow-Octo/Interface/AddOns/pandaQuest/media/Textures/Mobile/Tracker",
)
OUTPUT = os.path.join("media", "Textures", "Tracker", "Mobile")

COPIED = [
    "Highlight", "Quest_Frame",
    "Open_Journal", "Open_Journal_Divider_L", "Open_Journal_Divider_R",
]

# Output name -> PIL rotation (degrees counter-clockwise) of the down arrow.
ARROWS = [("Arrow_Down", 0), ("Arrow_Right", 90), ("Arrow_Up", 180)]


def write_tga_rle(image, path):
    image.save(path, format="TGA", compression="tga_rle")
    with open(path, "rb") as handle:
        header = handle.read(18)
    if len(header) != 18 or header[2] != 10 or header[16] != 32 or header[17] != 8:
        raise ValueError("RLE TGA writer did not produce the proven type-10 header")
    written = Image.open(path)
    if written.mode != "RGBA" or written.size != image.size or written.tobytes() != image.tobytes():
        raise ValueError("conversion changed a pixel of " + path)


def main():
    if not os.path.isdir(SOURCE):
        sys.exit("missing source folder: " + SOURCE)
    os.makedirs(OUTPUT, exist_ok=True)
    for name in COPIED:
        source = os.path.join(SOURCE, "PQ_Mobile_" + name + ".tga")
        target = os.path.join(OUTPUT, "UQ_Mobile_" + name + ".tga")
        with open(source, "rb") as handle:
            header = handle.read(18)
        if header[2] != 10 or header[16] != 32:
            raise ValueError(source + " is not a 32-bit RLE TGA")
        shutil.copyfile(source, target)
        print("copied", target)

    arrow = Image.open(os.path.join(SOURCE, "PQ_Mobile_Dropdown_Arrow.tga")).convert("RGBA")
    glyph = arrow.crop(arrow.getchannel("A").getbbox())
    for name, angle in ARROWS:
        turned = glyph.rotate(angle, expand=True)
        cell = Image.new("RGBA", arrow.size, (0, 0, 0, 0))
        cell.paste(turned, ((cell.width - turned.width) // 2, (cell.height - turned.height) // 2))
        target = os.path.join(OUTPUT, "UQ_Mobile_" + name + ".tga")
        write_tga_rle(cell, target)
        print("wrote", target)


if __name__ == "__main__":
    main()
