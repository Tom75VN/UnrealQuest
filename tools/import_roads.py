"""Copy the road network and the route's dot art from unrealMap (same author).

    python -B tools/import_roads.py          writes Database/roads.lua and the two textures
    python -B tools/import_roads.py --check  fails when they no longer match

unrealMap generates both (its tools/build_search_roads.py and ROAD_NETWORK.md, and its
tools/build_route_stroke.py and build_sky_art.py). Only the names change here: the data
lives under UnrealQuestData, and every texture basename is this addon's own
(textures.addon_paths_resolved_by_basename).
"""
import sys
from pathlib import Path

ADDON = Path(__file__).resolve().parents[1]
SOURCE = ADDON.parent / "unrealMap"
HEADER = """-- UnrealQuest bundled world data.
-- The roads, trails and city gates of both continents, as a routable network.
-- Copied from unrealMap by tools/import_roads.py. See Database/CREDITS.md.

"""


def outputs():
    text = (SOURCE / "SearchData/Roads.lua").read_bytes().decode("ascii").replace("\r\n", "\n")
    for name, new in (("roadDigits", "roadDigits"), ("roads", "roads"),
                      ("island", "roadIsland"), ("capitals", "roadCapitals")):
        assert text.count(f"unrealMapSearch.{name} =") == 1, name
        text = text.replace(f"unrealMapSearch.{name} =", f"UnrealQuestData.{new} =")
    assert "unrealMapSearch" not in text
    art = SOURCE / "Media/Textures/UI"
    route = ADDON / "media/Textures/Map/Route"
    return {ADDON / "Database/roads.lua": (HEADER + text).encode("ascii"),
            route / "UQRouteDot.tga": (art / "unrealmap-route-dot.tga").read_bytes(),
            route / "UQRouteGlow.tga": (art / "unrealmap-sky-glow.tga").read_bytes()}


for path, body in outputs().items():
    if "--check" in sys.argv:
        assert path.read_bytes() == body, path
    else:
        path.write_bytes(body)
    print(path.relative_to(ADDON), len(body))
