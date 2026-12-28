from __future__ import print_function

import os
import shutil
import struct

import etcpak
from PIL import Image


DATA_ROOT = r"C:\Developement\unrealQuest_Data\Zones-Image"
GENERATED_ROOT = r"C:\Users\User\.codex\generated_images\01a227d9-14d3-7243-ae0c-01604f946530"
ASSETS = (
    ("the-barrens", "exec-252b788d-8545-4893-914d-bb46a0fe4d66.png"),
    ("thunder-bluff", "exec-866c4166-8e52-4bba-a855-896bf7080d6b.png"),
)


def smoothstep(value):
    value = max(0.0, min(1.0, value))
    return value * value * (3.0 - 2.0 * value)


def make_alpha(width, height):
    horizontal_start = width * 0.46
    horizontal_end = width * 0.76
    bottom_start = height * 0.78
    bottom_end = height - 1.0
    data = bytearray(width * height)
    offset = 0
    for y in range(height):
        if y <= bottom_start:
            vertical = 1.0
        else:
            vertical = 1.0 - smoothstep((y - bottom_start) / (bottom_end - bottom_start))
        for x in range(width):
            horizontal = smoothstep((x - horizontal_start) / (horizontal_end - horizontal_start))
            data[offset] = int(round(255.0 * horizontal * vertical))
            offset += 1
    return Image.frombytes("L", (width, height), bytes(data))


def direct_resize(source, size):
    rgb = source.convert("RGB").resize(size, Image.Resampling.LANCZOS)
    alpha = source.getchannel("A").resize(size, Image.Resampling.LANCZOS)
    result = rgb.convert("RGBA")
    result.putalpha(alpha)
    return result


def pad_for_bc3(image):
    width, height = image.size
    padded_width = max(4, ((width + 3) // 4) * 4)
    padded_height = max(4, ((height + 3) // 4) * 4)
    if (padded_width, padded_height) == image.size:
        return image
    padded = Image.new("RGBA", (padded_width, padded_height))
    pixels = padded.load()
    source = image.load()
    for y in range(padded_height):
        for x in range(padded_width):
            pixels[x, y] = source[min(x, width - 1), min(y, height - 1)]
    return padded


def write_blp(source, destination):
    sizes = (
        (512, 128), (256, 64), (128, 32), (64, 16), (32, 8),
        (16, 4), (8, 2), (4, 1), (2, 1), (1, 1),
    )
    encoded = []
    for size in sizes:
        mip = direct_resize(source, size)
        padded = pad_for_bc3(mip)
        block = etcpak.compress_bc3(padded.tobytes(), padded.width, padded.height)
        expected = ((size[0] + 3) // 4) * ((size[1] + 3) // 4) * 16
        if len(block) != expected:
            raise RuntimeError("%s mip compressed to %d bytes, expected %d" % (size, len(block), expected))
        encoded.append(block)

    offsets = [0] * 16
    lengths = [0] * 16
    cursor = 148 + 1024
    for index, block in enumerate(encoded):
        offsets[index] = cursor
        lengths[index] = len(block)
        cursor += len(block)

    header = bytearray()
    header.extend(b"BLP2")
    header.extend(struct.pack("<I", 1))
    header.extend(struct.pack("<BBBB", 2, 8, 7, 1))
    header.extend(struct.pack("<II", 512, 128))
    header.extend(struct.pack("<16I", *offsets))
    header.extend(struct.pack("<16I", *lengths))
    if len(header) != 148:
        raise RuntimeError("BLP header is not 148 bytes")

    with open(destination, "wb") as output:
        output.write(header)
        output.write(bytes(1024))
        for block in encoded:
            output.write(block)
    if os.path.getsize(destination) != 88612:
        raise RuntimeError("BLP is not exactly 88612 bytes")


def build(slug, generated_name):
    generated_path = os.path.join(GENERATED_ROOT, generated_name)
    master_path = os.path.join(DATA_ROOT, "Masters", slug + "-generation.png")
    original_path = os.path.join(DATA_ROOT, "Originals", slug + ".png")
    runtime_path = os.path.join(DATA_ROOT, "Runtime", slug + ".blp")
    for destination in (master_path, original_path, runtime_path):
        if os.path.exists(destination):
            raise RuntimeError("Refusing to overwrite existing asset: " + destination)

    shutil.copy2(generated_path, master_path)
    master = Image.open(master_path).convert("RGB")
    width, height = master.size
    crop_height = width // 4
    if crop_height > height:
        raise RuntimeError("Master is not tall enough for a 4:1 crop")
    top = (height - crop_height) // 2
    original = master.crop((0, top, width, top + crop_height)).convert("RGBA")
    original.putalpha(make_alpha(width, crop_height))
    original.save(original_path, format="PNG", optimize=True)
    write_blp(original, runtime_path)
    print(slug, master.size, original.size, os.path.getsize(runtime_path))


for asset in ASSETS:
    build(*asset)
