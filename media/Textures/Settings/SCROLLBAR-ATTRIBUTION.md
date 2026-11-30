# Scrollbar texture attribution

`minimal-scrollbar-proportional.tga` and `minimal-scrollbar-vertical.tga` draw
the Modern WoW scrollbars of the mobile quest journal (`Quest/MobileJournal.lua`,
`Client.MOBILE_JOURNAL.MODERN` in `Compatibility/ClientAPI.lua`), the same bar
unrealUI's Modern WoW lists draw (`M.modernWow.scrollbar`), so the control is
the same with or without that addon present.

Both were copied byte-for-byte from unrealUI's `media/Textures/modern-wow/ui/`.

| file | size | copied from | members used |
| --- | --- | --- | --- |
| `minimal-scrollbar-proportional.tga` | 64x64 | `modern-wow/ui/minimal-scrollbar-proportional.tga` (`MinimalScrollbarProportional`) | `minimal-scrollbar-arrow-top` (1..18 x 1..12), `minimal-scrollbar-arrow-bottom` (20..37 x 1..12), `minimal-scrollbar-track-top` (39..47 x 14..22), `minimal-scrollbar-track-bottom` (49..57 x 1..9), `minimal-scrollbar-thumb-top` (39..47 x 1..9), `minimal-scrollbar-thumb-bottom` (40..48 x 27..63) |
| `minimal-scrollbar-vertical.tga` | 64x1024 | `modern-wow/ui/minimal-scrollbar-vertical.tga` (`MinimalScrollbarVertical`) | `!minimal-scrollbar-track-middle` (1..9 x 0..1), `minimal-scrollbar-thumb-middle` (31..39 x 1..716) |

## Origin

Blizzard Entertainment UI art (Dragonflight `MinimalScrollBar`, atlas members
of build 10.0.2.46801), converted by unrealUI to RLE-compressed 32-bit TGA
(origin bottom-left, descriptor 0x08) with no pixel changed. See unrealUI's
`media/Textures/modern-wow/ATTRIBUTION.md` for the full provenance.

It is imported as interoperability reference for a client-side interface
reimplementation, by explicit decision of the author of both addons. This is
not a licence grant, and this note must stay with the file.
