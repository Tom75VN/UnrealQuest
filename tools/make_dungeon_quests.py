"""Generate Database/dungeon_quests.lua: which quests belong to which instance.

Source: the VMaNGOS world database (the one Database/ comes from), read-only,
plus this addon's own Database/ tables. Only quests this addon already bundles
are listed, and only when the data records where they start.

A quest belongs to an instance when either
  * VMaNGOS files it under that instance (quest_template.ZoneOrSort names an
    area on the instance's map, or an area carrying the instance's name); or
  * no instance is filed, and something the quest needs -- a creature, an
    object, an item, its giver or its turn-in -- exists only inside at most
    MAX_SHARED instances. An item many instances drop (a scourgestone) says
    nothing about where the quest is done, so it is ignored.

The items those quests reward are written beside the lists, with the icon and
quality of each, so the window can draw them before the client knows the item.

    py -3.10 -B tools/make_dungeon_quests.py [path to mangos.sqlite]
"""
import collections
import os
import sqlite3
import sys

import lupa

HERE = os.path.dirname(os.path.abspath(__file__))
DATABASE = os.path.join(os.path.dirname(HERE), "Database")
SOURCE = "C:/Developement/unrealQuest_Data/sqlite-dump/mangos.sqlite"
TARGET = os.path.join(DATABASE, "dungeon_quests.lua")
MAX_SHARED = 2
PER_LINE = 12
# A Darkmoon Faire fortune sends to a chest in a dungeon; it is no dungeon quest.
SKIP_TITLES = ("Your Fortune Awaits You...",)


def load_bundled():
    rt = lupa.LuaRuntime(unpack_returned_tuples=True)
    for name in ("init", "instances", "items", "quests-itemreq", "quests"):
        with open(os.path.join(DATABASE, name + ".lua"), encoding="utf-8") as handle:
            rt.execute(handle.read())
    return rt.globals().UnrealQuestData


def load_rewards(source, wanted):
    """{quest: (choice, given)}, each [(item, count)], and {item: (icon, quality)}."""
    columns = []
    for prefix, count in (("RewChoiceItem", 6), ("RewItem", 4)):
        for index in range(1, count + 1):
            columns += ["%sId%d" % (prefix, index), "%sCount%d" % (prefix, index)]
    rewards = {}
    for row in source.execute("select entry, %s from quest_template order by patch"
                              % ", ".join(columns)):
        if row[0] in wanted:
            pairs = [(row[i], max(1, row[i + 1])) for i in range(1, len(row), 2)]
            choice = [pair for pair in pairs[:6] if pair[0]]
            given = [pair for pair in pairs[6:] if pair[0]]
            rewards[row[0]] = (choice, given)
    used = {item for lists in rewards.values() for pairs in lists for item, _ in pairs}
    items = {}
    for item, icon, quality in source.execute(
            "select i.entry, d.icon, i.quality from item_template i "
            "join item_display_info d on d.ID = i.display_id order by i.patch"):
        if item in used and icon:
            items[item] = (icon, quality)
    lost = used - set(items)
    if lost:
        print("no icon for items:", sorted(lost))
    return {quest: lists for quest, lists in rewards.items() if lists[0] or lists[1]}, items


def values(table):
    return list(table.values()) if table else []


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else SOURCE
    source = sqlite3.connect("file:" + path.replace("\\", "/") + "?mode=ro", uri=True)
    data = load_bundled()
    instances = {map_id: row["name"] for map_id, row in data["instances"].items()}
    by_name = {name: map_id for map_id, name in instances.items()}

    area_instance = {}
    for area, map_id, name in source.execute("select entry, map_id, name from area_template"):
        if map_id in instances:
            area_instance[area] = map_id
        elif name in by_name:
            area_instance[area] = by_name[name]

    filed, skipped = {}, set()
    for quest, zone, title in source.execute(
            "select entry, ZoneOrSort, Title from quest_template order by patch"):
        filed[quest] = area_instance.get(zone)
        if title in SKIP_TITLES:
            skipped.add(quest)

    spawns = {"U": collections.defaultdict(set), "O": collections.defaultdict(set)}
    for row in source.execute("select map, id, id2, id3, id4, id5 from creature"):
        for unit in row[1:]:
            if unit:
                spawns["U"][unit].add(row[0])
    for map_id, thing in source.execute("select map, id from gameobject"):
        spawns["O"][thing].add(map_id)

    def inside(maps):
        """The instances of a target found nowhere else, or an empty set."""
        if maps and len(maps) <= MAX_SHARED and all(m in instances for m in maps):
            return set(maps)
        return set()

    def item_maps(item):
        record = data["items"][item]
        maps = set()
        if record:
            for kind in ("U", "O"):
                if record[kind]:
                    for entity in record[kind].keys():
                        maps |= spawns[kind][entity] or {-1}
            if record["V"]:
                maps.add(-1)
        return maps

    lists = collections.defaultdict(set)
    for quest, record in data["quests"].items():
        if not record["start"] or quest in skipped:
            continue
        found = {filed[quest]} if filed.get(quest) else set()
        if not found:
            for relation in (record["start"], record["obj"], record["end"]):
                if not relation:
                    continue
                for kind in ("U", "O"):
                    for entity in values(relation[kind]):
                        found |= inside(spawns[kind][entity])
                for item in values(relation["I"]):
                    found |= inside(item_maps(item))
        for map_id in found:
            lists[map_id].add(quest)

    missing = [name for map_id, name in instances.items() if not lists[map_id]]
    if missing:
        sys.exit("no quest found for: " + ", ".join(missing))

    lines = [
        "-- UnrealQuest quests of each dungeon and raid, by instance map ID.",
        "-- Generated by tools/make_dungeon_quests.py from VMaNGOS; do not edit.",
        'UnrealQuestData["dungeon_quests"] = {',
    ]
    for map_id in sorted(lists):
        quests = sorted(lists[map_id])
        lines.append("  -- " + instances[map_id])
        lines.append("  [%d] = {" % map_id)
        for index in range(0, len(quests), PER_LINE):
            lines.append("    " + " ".join("%d," % q for q in quests[index:index + PER_LINE]))
        lines.append("  },")
        print("%4d  %-28s %d" % (map_id, instances[map_id], len(quests)))
    lines.append("}")

    rewards, items = load_rewards(source, set().union(*lists.values()))
    lines += [
        "",
        "-- What they reward: C = one of these, R = all of these, as item, count, ...",
        'UnrealQuestData["dungeon_rewards"] = {',
    ]
    for quest in sorted(rewards):
        parts = []
        for key, pairs in zip("CR", rewards[quest]):
            if pairs:
                parts.append("%s={%s}" % (key, ",".join("%d,%d" % pair for pair in pairs)))
        lines.append("  [%d]={%s}," % (quest, ",".join(parts)))
    lines += ["}", "", "-- Their icon under Interface\\Icons, and quality.",
              'UnrealQuestData["dungeon_reward_items"] = {']
    for item in sorted(items):
        lines.append('  [%d]={"%s",%d},' % ((item,) + items[item]))
    lines.append("}")
    print("%d quests reward %d items" % (len(rewards), len(items)))
    with open(TARGET, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines) + "\n")
    print("wrote %d quests to %s" % (len(set().union(*lists.values())), TARGET))


if __name__ == "__main__":
    main()
