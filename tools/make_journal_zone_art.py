"""Build the mobile quest journal's header art (zones, dungeons, raids,
classes, professions) and its index.

Sources (the art project's game-ready exports, BLP2 DXT5, 512x128: the art on
the right, the left side faded to alpha 0):
    zones        C:/Developement/unrealQuest_Data/Zones-Image/Runtime/<slug>.blp
                 (override with UQ_ZONE_ART_SOURCE)
    dungeons     <that folder>/../#Dungeons/Runtime/<slug>.blp
    raids        <that folder>/../#Raids/Runtime/<slug>.blp
    classes      <that folder>/../#Classes/Runtime/<slug>.blp
    professions  <that folder>/../#Profession/Runtime/<slug>.blp
A .tga beside a .blp is the art project's working copy and is ignored; a slug
with only a .tga is an error. A slug in UNLINKABLE is skipped with its reason.

Output:  media/Textures/QuestLog/{Zones,Dungeons,Raids,Classes,Profession}/
         <slug>.blp and Data/JournalZoneArt.lua:
           UQ.journalZoneArt   area ID  -> art key (zones, dungeons, raids)
           UQ.journalClassArt  class ID -> { art = key, names = {...} }
           UQ.journalSkillArt  skill ID -> { art = key, names = {...} }
         An art key is the path under media/Textures/QuestLog/ without
         extension ("Zones\\the-barrens"). names are the quest-log header
         names the category may show under, in enUS, frFR, ruRU and zhCN.

<slug> is the English name in lowercase words joined by "-"
("silverpine-forest", "first-aid"). Zones, dungeons and raids match
Database/enUS/zones.lua (a name several areas carry maps all of them; a
dungeon's art needs its own area, AreaZoneArt never lends it an outer zone's),
professions Database/enUS/professions.lua
(localized names from Database/<locale>/professions.lua), classes the CLASSES
table below.

Each file is validated and copied verbatim: addon BLP2 DXT5 renders from an
extensionless path (textures.addon_blp2_dxt5_map_tiles_supported). The art
fills the whole canvas, Client.MOBILE_JOURNAL.ZONE_ART_BOX. The index and the
output folders are rebuilt from the sources every run, so a removed image
drops out of both.

Run from the addon root:  python tools/make_journal_zone_art.py
"""

import os
import re
import shutil
import struct
import sys

from PIL import Image

ROOT = os.getcwd()
SOURCE = os.environ.get("UQ_ZONE_ART_SOURCE",
                        "C:/Developement/unrealQuest_Data/Zones-Image/Runtime")
SOURCE_BASE = os.path.dirname(os.path.normpath(SOURCE))
TEXTURES = os.path.join(ROOT, "media", "Textures", "QuestLog")
DATABASE = os.path.join(ROOT, "Database")
INDEX = os.path.join(ROOT, "Data", "JournalZoneArt.lua")
LOCALES = ("enUS", "frFR", "ruRU", "zhCN")

# Art size, the whole canvas; mirrored in Client.MOBILE_JOURNAL.ZONE_ART_BOX.
ART_WIDTH, ART_HEIGHT = 512, 128

# Class ID (third return of UnitClass, the bit in quests[id].class) -> the
# quest-log header names for that class: enUS, frFR, ruRU, zhCN.
CLASSES = {
    "warrior": (1, ("Warrior", "Guerrier", "Воин", "战士")),
    "paladin": (2, ("Paladin", "Paladin", "Паладин", "圣骑士")),
    "hunter": (3, ("Hunter", "Chasseur", "Охотник", "猎人")),
    "rogue": (4, ("Rogue", "Voleur", "Разбойник", "潜行者")),
    "priest": (5, ("Priest", "Prêtre", "Жрец", "牧师")),
    "shaman": (7, ("Shaman", "Chaman", "Шаман", "萨满祭司")),
    "mage": (8, ("Mage", "Mage", "Маг", "法师")),
    "warlock": (9, ("Warlock", "Démoniste", "Чернокнижник", "术士")),
    "druid": (11, ("Druid", "Druide", "Друид", "德鲁伊")),
}


# Exports no area, class or skill can carry, skipped rather than shipped.
UNLINKABLE = {
    "lower-blackrock-spire": "no area of that name: both wings are the one "
                             "Blackrock Spire area (1583), which has its own art",
    "upper-blackrock-spire": "no area of that name: both wings are the one "
                             "Blackrock Spire area (1583), which has its own art",
}


def key(name):
    return re.sub(r"[^a-z0-9]", "", name.lower())


def load_names(path):
    names = {}
    pattern = re.compile(r'^\s*\[(\d+)\]\s*=\s*"((?:[^"\\]|\\.)*)"')
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            match = pattern.match(line)
            if match:
                names[int(match.group(1))] = match.group(2).replace('\\"', '"').replace("\\'", "'")
    return names


def copy_blp(source, target):
    with open(source, "rb") as handle:
        header = handle.read(20)
    # BLP2: magic, type, compression (2 = DXT), alpha depth, alpha type
    # (7 = DXT5), mip flag, then width and height.
    if len(header) != 20 or header[:4] != b"BLP2" or header[8] != 2 \
            or header[9] != 8 or header[10] != 7:
        sys.exit("%s: needs BLP2 DXT5 with 8-bit alpha" % source)
    size = struct.unpack("<II", header[12:20])
    if size != (ART_WIDTH, ART_HEIGHT):
        sys.exit("%s: size %dx%d, expected %dx%d" % ((source,) + size + (ART_WIDTH, ART_HEIGHT)))
    image = Image.open(source)
    if image.size != size:
        sys.exit("%s does not decode" % source)
    shutil.copyfile(source, target)


def lua_string(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def import_folder(source, folder, resolve):
    """Copy every <slug>.blp of source into QuestLog/<folder>/; resolve(slug)
    returns the IDs it maps to, or None. Yields (slug, art key, ids)."""
    if not os.path.isdir(source):
        sys.exit("missing source folder: " + source)
    output = os.path.join(TEXTURES, folder)
    os.makedirs(output, exist_ok=True)
    sources = os.listdir(source)
    blps = set(os.path.splitext(f)[0] for f in sources if f.lower().endswith(".blp"))
    written = set()
    results = []
    for filename in sorted(sources):
        slug, extension = os.path.splitext(filename)
        if extension.lower() == ".tga" and slug not in blps:
            sys.exit("%s: export it as %s.blp (BLP2 DXT5)" % (filename, slug))
        if extension.lower() != ".blp":
            continue
        if slug in UNLINKABLE:
            print("skipped %s/%s: %s" % (folder, slug, UNLINKABLE[slug]))
            continue
        if not re.match(r"^[a-z0-9]+(-[a-z0-9]+)*$", slug):
            sys.exit("%s: slug must be lowercase words joined by -" % filename)
        ids = resolve(slug)
        if not ids:
            sys.exit("%s: no %s named %r" % (filename, folder, slug))
        copy_blp(os.path.join(source, filename), os.path.join(output, slug + ".blp"))
        written.add(slug + ".blp")
        results.append((slug, folder + "\\" + slug, sorted(ids)))
        print("%s/%s -> %s" % (folder, slug, ", ".join(str(i) for i in sorted(ids))))
    for filename in os.listdir(output):
        if filename not in written:
            os.remove(os.path.join(output, filename))
            print("removed stale %s/%s" % (folder, filename))
    return results


def category_lines(name, entries, comment):
    lines = ["", "UQ.%s = {" % name]
    for entry_id in sorted(entries):
        art, names = entries[entry_id]
        lines.append("    [%d] = { art = %s, names = { %s } }, -- %s" % (
            entry_id, lua_string(art), ", ".join(lua_string(n) for n in names),
            comment(entry_id)))
    lines.append("}")
    return lines


def write_index(zones, zone_names, classes, skills, skill_names):
    lines = [
        "--[[",
        "UnrealQuest / Data/JournalZoneArt.lua",
        "",
        "The mobile quest journal's header art. An art key is the file under",
        "media/Textures/QuestLog/ without extension. A texture path cannot be",
        "tested for existence on this client",
        "(textures.gettexture_echoes_missing_path), so only what is listed here",
        "gets art; every other quest page shows none.",
        "",
        "  journalZoneArt   area ID -> art key (zones, dungeons, raids)",
        "  journalClassArt  class ID -> art key and the class's quest-log",
        "                   header names (enUS, frFR, ruRU, zhCN)",
        "  journalSkillArt  skill line ID -> the same, for professions",
        "",
        "Generated by tools/make_journal_zone_art.py. Regenerate rather than",
        "hand-edit.",
        "]]",
        "",
        "local UQ = UnrealQuest",
        "",
        "UQ.journalZoneArt = {",
    ]
    for area_id in sorted(zones):
        lines.append("    [%d] = %s, -- %s" % (area_id, lua_string(zones[area_id]),
                                               zone_names.get(area_id, "?")))
    lines.append("}")
    class_by_id = dict((cid, slug) for slug, (cid, _) in CLASSES.items())
    lines += category_lines("journalClassArt", classes, lambda i: class_by_id[i])
    lines += category_lines("journalSkillArt", skills,
                            lambda i: skill_names["enUS"].get(i, "?"))
    with open(INDEX, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines) + "\n")


def unique(values):
    seen = []
    for value in values:
        if value and value not in seen:
            seen.append(value)
    return seen


def main():
    zone_names = load_names(os.path.join(DATABASE, "enUS", "zones.lua"))
    zones_by_key = {}
    for area_id, name in zone_names.items():
        zones_by_key.setdefault(key(name), []).append(area_id)
    skill_names = dict((locale, load_names(os.path.join(DATABASE, locale, "professions.lua")))
                       for locale in LOCALES)
    skills_by_key = {}
    for skill_id, name in skill_names["enUS"].items():
        skills_by_key.setdefault(key(name), []).append(skill_id)

    zones = {}
    for source, folder in ((SOURCE, "Zones"),
                           (os.path.join(SOURCE_BASE, "#Dungeons", "Runtime"), "Dungeons"),
                           (os.path.join(SOURCE_BASE, "#Raids", "Runtime"), "Raids")):
        for slug, art, ids in import_folder(source, folder, lambda s: zones_by_key.get(key(s))):
            for area_id in ids:
                if area_id in zones and zones[area_id] != art:
                    sys.exit("%s: area %d already has %s" % (slug, area_id, zones[area_id]))
                zones[area_id] = art

    classes = {}
    for slug, art, ids in import_folder(os.path.join(SOURCE_BASE, "#Classes", "Runtime"), "Classes",
                                        lambda s: s in CLASSES and [CLASSES[s][0]]):
        classes[ids[0]] = (art, unique(CLASSES[slug][1]))

    skills = {}
    for _, art, ids in import_folder(os.path.join(SOURCE_BASE, "#Profession", "Runtime"), "Profession",
                                     lambda s: skills_by_key.get(key(s))):
        for skill_id in ids:
            skills[skill_id] = (art, unique(skill_names[locale].get(skill_id) for locale in LOCALES))

    write_index(zones, zone_names, classes, skills, skill_names)
    print("wrote %d areas, %d classes, %d skills to %s" % (len(zones), len(classes), len(skills), INDEX))


if __name__ == "__main__":
    main()
