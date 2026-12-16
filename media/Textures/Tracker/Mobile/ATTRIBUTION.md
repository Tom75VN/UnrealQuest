# Mobile tracker texture attribution

These textures draw the mobile quest tracker (`Quest/MobileTracker.lua`,
"Mobile quest tracker" in `Compatibility/ClientAPI.lua`) and the mobile
world-map quest drawer (`Quest/MapDrawer.lua`).

`tools/make_mobile_tracker_art.py` copies them byte-for-byte from pandaQuest's
`media/Textures/Mobile/Tracker` (32-bit RLE type-10 TGAs), renamed `PQ_` -> `UQ_`,
except the nine-slice frame and the title divider: `tools/make_mobile_frame_art.py`
cuts the frame from the project's own bronze frame
(`#src/UQ_Mobile_Frame_Source.png`), filled with the panel colour inside the
rim, its black inner shadow painted over, and draws the divider as that rim in
miniature, in its colours, faded at both ends.
The three `UQ_Mobile_Arrow_*` files are pandaQuest's
`PQ_Mobile_Dropdown_Arrow.tga` turned down, right and up and centred in their
32x32 cell, because this client ignores the rotated eight-value `SetTexCoord`.

| file | size | visible box | drawn as |
| --- | --- | --- | --- |
| `UQ_Mobile_Frame_*` (TL T TR L R BL B BR) | 128x128 | whole file | HD nine-slice panel, cards, map drawer |
| `UQ_Mobile_Frame_C` | 32x32 | whole file | solid panel fill |
| `UQ_Mobile_Highlight` | 512x128 | whole file | map drawer's followed quest card, gold bar on the left, cut in nine |
| `UQ_Mobile_Quest_Frame` | 512x64 | whole file | map drawer's quest cards, cut in nine |
| `UQ_Mobile_Title_Divider` | 512x8 | whole file | engraved rule under the header |
| `UQ_Mobile_Open_Journal` | 256x64 | 0..197 x 0..40 | Open Journal / Unpin button face |
| `UQ_Mobile_Open_Journal_Divider_L/R` | 128x16 | 0..60 x 0..16 | ornaments beside the button |
| `UQ_Mobile_Arrow_Down/Right/Up` | 32x32 | centred glyph | fold and quest-switch chevrons |
| `UQ_Mobile_QuestWindow_*` (TL T TR L R BL B BR; C) | 64x64; 32x32 | whole file | reward card beside the quest window: the client's own window border, cut by `tools/make_mobile_quest_window_art.py` |
| `UQ_Mobile_Move_Glow` | 256x256 | whole file, middle empty | glow around the panel while it is moved |

`UQ_Mobile_Move_Glow` is unrealUI's controller focus glow
(`unrealUI/media/Textures/Mobile/pad-glow.tga`, same author), copied
byte-for-byte.
