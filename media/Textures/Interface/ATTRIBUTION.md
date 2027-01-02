# Shared interface texture attribution

Button art shared across UnrealQuest's interface (quest log, quest dialogue,
tracker, settings), not tied to one window. Each file was copied byte-for-byte
from unrealUI's `modern-wow` theme media
(`unrealUI/media/Textures/modern-wow/`): no pixel, dimension or colour was
changed, and the cell geometry in `Compatibility/ClientAPI.lua` is measured
against these exact canvases.

| file | size | copied from | use |
| --- | --- | --- | --- |
| `128RedButton.tga` | 512x2048 | `buttons/128RedButton.tga` | Red three-slice button, pressed row and hover glow: quest log Show/Track buttons, tracker fold hover, settings steppers, source of the dialogue action button (`tools/make_dialogue_action_button.py`). |
| `128GoldRedButton.tga` | 512x1024 | `buttons/128GoldRedButton.tga` | Gold-rimmed red three-slice button: the quest log's Following button. |
| `QuestLogRedButton.tga` | 256x128 | `ui/red-button.tga` | Dragonflight octagonal button atlas: a 5x3 grid of 34x38 cells, first at (2,2), stepping 38 across and 40 down. The close column and the shared hover glow are drawn, on the standalone Quest Log's close button and as the tracker's hover glow. |

These files come from elsewhere:

| file | size | copied from | use |
| --- | --- | --- | --- |
| `uq-gauges.tga` | 128x128 | UnrealHomefront's `media/Textures/UHGauges.tga`, byte-for-byte, same author | Gauge track and fills of the dungeon quests window (`Client.Art.GAUGE`). |
| `uq-gold-frame.tga` | 128x64 | The bevelled frame of UnrealHomefront's `UHFrames`, same author, from its painting `Frames.png`, turned grey and packed by `tools/make_window_border.py` | Line and shape of the boxes inside the dungeon quests window (`Client.Art.PANEL`). |
| `../Icons/dungeon-entrance.tga`, `../Icons/raid-entrance.tga` and their `-turning.blp` | 64x64, 512x512 | The game's dungeon and raid portal icons, painted larger and supplied by the author, packed by unrealMap's `tools/build_entrance_art.py`. Blizzard Entertainment design; not a licence grant. | Entrances: turning on the world map (64 pictures), still on the minimap, in menus and in the dungeon quests window. |
| `../Icons/quest-locked.tga` | 32x32 | WoW Forever `interface/lfgframe/ui-lfg-icon-lock`, converted from PNG to RLE 32-bit TGA, no pixel changed. Blizzard Entertainment UI art; not a licence grant. | Lock of a quest that cannot be taken yet, in the same window. |

Basenames stay unique across the addon: this client resolves addon textures
by basename (`textures.addon_paths_resolved_by_basename`).

## Origin and licence

DragonflightUI-Reforged (Guzruul; reforged by Stormhand), converted by
unrealUI to RLE-compressed 32-bit TGA (image type 10, descriptor 0x08). See
unrealUI's `media/Textures/modern-wow/ATTRIBUTION.md` for the full
provenance.

DragonflightUI ships **no LICENSE file** and part of the art derives from
Blizzard UI assets. Imported by explicit decision of the author of these
addons. This is not a licence grant, it says nothing about redistribution
rights, and this note must stay with the files.
