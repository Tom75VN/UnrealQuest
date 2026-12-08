"""Keep the original dark rim and tones with a continuous, subtle wide face."""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "media/Textures/QuestLog/Mobile"
SOURCE = ROOT / "tools/art/mobile"


def build():
    master = Image.new("RGBA", (640, 128))
    gold = Image.new("RGBA", (640, 128))
    middle = Image.open(SOURCE / "button-dark-middle-original.png").convert("RGBA")
    for suffix, name, left, width in (("l", "left", 0, 64), ("m", "middle", 64, 512),
                                      ("r", "right", 576, 64)):
        original = Image.open(SOURCE / ("button-dark-" + name + "-original.png")).convert("RGBA")
        master.paste(original.resize((width, 128), Image.Resampling.BILINEAR), (left, 0))
        gold.paste(Image.open(DEST / ("UQ_Journal_Button_Gold_" + suffix.upper() + ".tga")), (left, 0))
    grain = gold.convert("L")
    # One face across both joins; the thin original rim is never recoloured.
    for y in range(14, 82):
        mean = sum(grain.getpixel((x, y)) for x in range(16, 624)) / 608
        base = [sum(middle.getpixel((x, y))[c] for x in range(16)) / 16 for c in range(3)]
        for x in range(16, 624):
            blend = max(0, min(1, (x - 16) / 8, (623 - x) / 8,
                               (y - 14) / 5, (81 - y) / 5))
            old = master.getpixel((x, y))
            detail = (grain.getpixel((x, y)) - mean) * 0.18
            rgb = tuple(max(0, min(255, round(old[c] * (1 - blend) +
                        (base[c] + detail) * blend))) for c in range(3))
            master.putpixel((x, y), rgb + (old[3],))
    for suffix, left, right in (("l", 0, 64), ("m", 64, 576), ("r", 576, 640)):
        canvas = master.crop((left, 0, right, 128))
        canvas.save(DEST / ("UQ_Journal_Button_Dark_" + suffix.upper() + ".tga"), compression="tga_rle")


if __name__ == "__main__":
    build()
