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

### GokoxLootHistory (v2.0)

Raid and party loot history tracker. Records epic and legendary loot while you are in a group, with BiS/ALT tagging from `GokoxBiSTracker` when that addon is loaded.

Works with or without `GokoxBiSTracker`. BiS/ALT badges need `GokoxBiSTracker` enabled.

**Features**
- Raid/party loot history for epic and legendary items
- Emblems, badges, and other currencies are ignored
- History stays saved and viewable after you leave the group
- Resizable Excel-style columns
- BiS / ALT tagging using GokoxBiSTracker data
- Character filter (`All Characters`, `This Character`, saved alts) and Raid filter
- Quick filters: All, BiS / ALT, BiS Only
- Automatic spec detection on login and dual-spec swap
- Item icons, hover tooltips, Shift-click chat links, right-click announce
- Minimap button

**Slash commands**
- `/glh` — open the loot history window
- `/glh status` — show tracking status and saved raid count
- `/glh test` — inject a sample epic so you can check `/reload` persistence
- `/glh clear` — remove test entries
- `/glh debug` — toggle debug messages
- `/glh resetcols` — restore default column widths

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
4. Enable the addons on the character select AddOns list. Enable `GokoxBiSTracker` as well if you want BiS/ALT tagging in loot history.
