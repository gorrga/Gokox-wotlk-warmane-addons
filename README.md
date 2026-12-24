# Gokox WotLK / Warmane AddOns

Lightweight World of Warcraft **3.3.5a** addons for Warmane.

## Addons

### GokoxBiSTracker (v2.10)

BiS gear tracker for **ICC 25H**, **Ruby Sanctum 25H**, and **ToGC 25**. Shows a progress panel next to the Inspect and Character windows.

**Features**
- BiS / N / ALT / missing status for every gear slot
- Average item level, GearScore, and BiS completion
- Spec lists for all 31 specs (auto-detect, with a Change spec button)
- Inspect and Character (C) panels, resizable
- Hover a row for the BiS item tooltip and source; Shift-click to link in chat

**Slash commands**
- `/gbis` — show your own gear
- `/gbis target` — inspect your current target
- `/gbis auto` — toggle the panel on Inspect
- `/gbis char` — toggle the panel on Character (C)

### GokoxLootHistory (v1.7)

Raid and party loot history tracker. Records epic loot while you are in a group, with BiS/ALT tagging from `GokoxBiSTracker`.

**Requires `GokoxBiSTracker`.** Enable both addons.

**Features**
- Permanent raid/party loot history (epic items only)
- BiS / ALT tagging using GokoxBiSTracker data
- Toon and Raid filters
- Needs and Spec toggles
- Minimap button and export

**Slash commands**
- `/glh` — open the loot history window
- `/glh status` — show tracking status and saved raid count

## Installation (WotLK 3.3.5a)

1. Download or clone this repository.
2. Copy the addon folders into your game directory:

   `World of Warcraft/Interface/AddOns/`

   You should end up with:

   ```
   World of Warcraft/Interface/AddOns/GokoxBiSTracker/GokoxBiSTracker.toc
   World of Warcraft/Interface/AddOns/GokoxLootHistory/GokoxLootHistory.toc
   ```

3. Restart the game, or type `/reload` if the folders were already present.
4. Enable both addons on the character select AddOns list. `GokoxLootHistory` will not load without `GokoxBiSTracker`.
