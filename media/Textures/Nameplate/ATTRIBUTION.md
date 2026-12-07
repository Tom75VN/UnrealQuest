# Nameplate objective icons

Drawn left of a wanted creature's nameplate by `World/NameplateQuestIcon.lua`
("Quest numbers on nameplates" in `Compatibility/ClientAPI.lua`).

`tools/make_nameplate_objective_icons.py` builds both from the 130x130 captures
in `#src`, supplied by the author on 2026-12-07: it keeps the largest opaque
shape (dropping the bag capture's corner marker), crops, scales and centres it
on a 64x64 canvas, saved as a 32-bit RLE TGA.

| file | size | drawn when |
| --- | --- | --- |
| `UQ_Plate_Kill` | 64x64 | the objective line names the creature |
| `UQ_Plate_Loot` | 64x64 | the creature drops an item the quest wants or has you use |
