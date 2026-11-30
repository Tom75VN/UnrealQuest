# Options plate texture attribution

`options-plate.tga` draws the recessed plate behind the standalone settings
page (`Client.ApplySettingsPlate` in `Compatibility/ClientAPI.lua`), the same
surface unrealUI's settings window puts its pages on.

It was copied byte-for-byte from unrealUI's
`media/Textures/forever-wow/settings/options.tga`.

| file | size | copied from | members used |
| --- | --- | --- | --- |
| `options-plate.tga` | 1024x1024 | `forever-wow/settings/options.tga` (FileDataID 1318750) | `Options_InnerFrame` (1..887 x 150..768): its rims, corners and page field, drawn as a nine-slice without the category-list seam |

## minimal-slider-silver.tga

Draws the standalone settings sliders (`Client.CreateSettingsSlider`): the
bar as a three-slice and the thumb. Copied byte-for-byte from unrealUI's
`media/Textures/modern-wow/buttons/minimal-slider-silver.tga` (32x128), with
the cells unrealUI's `M.foreverWow.control.slider` uses: bar left
(14..25 x 41..58), middle (0..1 x 1..18), right (1..12 x 62..79), thumb
(1..21 x 20..39). **Derived art, not a Blizzard file**: a silver recolour of
Forever's `MinimalSliderWithSteppers` sheet (FileDataID 8086434) made for
unrealUI by its author; full provenance in unrealUI's
`media/Textures/modern-wow/ATTRIBUTION.md`.

## Origin

Blizzard Entertainment UI art from WoW Forever build 1.60.1.69913
(`Blizzard_Settings_Shared`), converted by unrealUI to RLE-compressed 32-bit
TGA with no pixel changed. See unrealUI's
`media/Textures/forever-wow/ATTRIBUTION.md` for the full provenance.

It is imported as interoperability reference for a client-side interface
reimplementation, by explicit decision of the author of both addons. This is
not a licence grant, and this note must stay with the file.
