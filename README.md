# Gokox WotLK / Warmane AddOns

Lightweight World of Warcraft **3.3.5a** addons for Warmane.

## ⚽ Gokox FPL

Separate Android-first fantasy football companion: **[Public web demo](https://gorrga.github.io/Gokox-wotlk-warmane-addons/)** · **[App (private access)](https://gokox-fpl-matchday.sparsecondor1024.chatgpt.site)** · **[Source & fictional demo](GokoxFPL/README.md)**. No personal league data is in this repository.

## ❤️ Credits & Acknowledgements

A special thank you to the addon authors, database maintainers, guide writers and Warmane players whose work inspired and informed this collection. See **[Credits & Sources](CREDITS.md)** for the full acknowledgements, source references, and attribution notes.

## Addons

### GokoxBiSTracker (v2.11)

BiS gear tracker for **ICC 25H**, **Ruby Sanctum 25H**, and **ToGC 25**. Shows a progress panel next to the Inspect and Character windows.

**Features**
- BiS / N / ALT / missing status for every gear slot
- Average item level, GearScore, and BiS completion based on actual equipped item IDs, including transmogged gear
- Spec lists for all 31 specs (auto-detect, with a Change spec button)
- Inspect and Character (C) panels, resizable
- Hover a row for the BiS item tooltip and source; Shift-click to link in chat

**Slash commands**
- `/gbis` — show your own gear
- `/gbis target` — inspect your current target
- `/gbis auto` — toggle the panel on Inspect
- `/gbis char` — toggle the panel on Character (C)
- `/gbis gear` — diagnose the resolved equipped-item IDs

### GokoxLootHistory (v2.5)

Raid and party loot history tracker. Records epic and legendary loot while you are in a group, with BiS/ALT tagging from `GokoxBiSTracker` when that addon is loaded.

Works with or without `GokoxBiSTracker`. BiS/ALT badges need `GokoxBiSTracker` enabled.

**Features**
- Raid/party loot history for epic and legendary items
- Emblems, badges, and other currencies are ignored
- History stays saved and viewable after you leave the group
- Resizable Excel-style columns
- BiS / ALT tagging using GokoxBiSTracker data
- Character filter lists only your played characters; a selected raid still shows every winner
- Each character sees only the raids recorded while playing that character. Untagged legacy raids appear only under All Characters
- Raid filter
- Quick filters: All, BiS / ALT, BiS Only, and Mine (only items won by the selected character)
- Automatic spec detection on login and dual-spec swap
- BiS / ALT badges always use the currently logged-in character's class/spec, even while browsing an archived alt raid
- Class-appropriate ICC heroic Marks of Sanctification are tagged BiS when they upgrade to a listed BiS tier piece; normal marks can be ALT upgrade steps
- Saved loot history is retained; the clear/delete and test-entry controls have been removed
- Raid names upgrade from a city hub to the instance, and boss names stay attached for later loot from the same kill
- Item icons, hover tooltips, Shift-click chat links, right-click announce
- Minimap button

**Slash commands**
- `/glh` — open the loot history window
- `/glh status` — show tracking status and saved raid count
- `/glh debug` — toggle debug messages
- `/glh resetcols` — restore default column widths

### GokoxACPModern (v3.2.0.118 / 3.3.0)

Dark modern-skinned Addon Control Panel. Based on ACP by sylvanaar, with a search bar, status filters, and live memory readouts.

**Features**
- Enable, disable, and reload addons without leaving the game
- Search by addon name
- Filter by memory, enabled, loaded, or disabled
- Live addon memory, refreshed while the panel is open
- Multi-part addon support

**How to use**
- Type `/acp`, or press Esc and open **AddOns**
- `/acp nochildren` — toggle LoadOnDemand child enabling
- `/acp norecurse` — toggle recursive enabling

### GokoxAutoSpam (v1.0)

Timed chat broadcaster. `GokoxAutoSpam_UI` is Load on Demand and loads the first time you open the window. Keep both folders enabled.

**Features**
- Message box with item-link support (Shift-click an item while the box is focused)
- Repeat interval, minimum 10 seconds
- Per-channel toggles: Say, Yell, Party, Raid, Guild, and joined chat channels
- Settings saved per character

**Slash commands**
- `/gas` or `/gokoxautospam` — open or close the window
- `/gas stop` — stop broadcasting

### GokoxDeathRecap (v2.3)

Clean death recap window. Requires **Skada** with its Deaths module enabled. `GokoxDeathRecap_UI` is Load on Demand and opens when you die, or when you ask for it. Keep both folders enabled.

**Features**
- Last 14 combat events before death
- Totals for damage taken, healing received, overkill, soaked, and max health
- Player switcher for group members and players Skada has recorded
- Open the same death in Skada
- Resizable window; size is saved

**Slash commands**
- `/gdr` — show the last death recap
- `/gdr reset` — restore the default window size and position
- `/testdeath` — open a sample recap so you can check the window without dying

### GokoxRaidBrowser (v8.0)

LFM raid chat browser. `GokoxRaidBrowser_Main` is Load on Demand and loads the first time you open the window. Keep both folders enabled. GearScore filtering works with GearScoreLite, GearScore, or a manual score.

**Features**
- Collects raid-looking LFM messages from chat
- Filter by raid, search text, GearScore, role, and lockout
- Whisper your spec, GearScore, and best matching achievement
- **Raid Comp** tab for buff and debuff coverage in the current group

**Slash commands**
- `/mrb` or `/gokox` — open or close the window
- `/mrb gs 5400` — set your GearScore when no GearScore addon is installed
- `/mrb check` — check spell and achievement ids
- `/mrb test` — add a sample LFM entry
- `/mrb reset` — restore the default window size
- `/mrb debug` — toggle skipped-chat debug messages

### GokoxBossGuide (v1.2.1)

ICC and Ruby Sanctum boss overviews for **10N**, **10H**, **25N**, and **25H**. `GokoxBossGuide` is a tiny always-loaded stub. `GokoxBossGuide_Core` is Load on Demand and loads when you open the guide, click the minimap button, or enter Icecrown Citadel or The Ruby Sanctum. Keep both folders enabled.

**Features**
- Overviews for all 12 Icecrown Citadel bosses and Halion
- Hit values, debuffs, phase triggers, and a fight timeline for each difficulty
- Compact semi-transparent table with role badges, spell icons, and hover tooltips
- Click the summary, timeline, or a phase header to post it to raid
- Shift-click an ability to link the spell; right-click posts a callout; Ctrl+Right-click sends a raid warning
- Optional DBM-Core sync for pull, wipe, kill, announce, and timer events
- The guide does not open by itself on pull, target change, or zone enter

**Slash commands**
- `/gbg` — toggle the guide
- `/gbg show` or `/gbg hide`
- `/gbg lock` — lock or unlock the frame
- `/gbg reset` — reset position and size
- `/gbg live` — toggle the live DBM strip
- `/gbg auto` — resync difficulty from the instance
- `/gbg minimap` — show or hide the minimap button
- `/gbg 10n`, `/gbg 10h`, `/gbg 25n`, `/gbg 25h`
- `/gbg marrowgar` — open a boss by name or short alias
- `/gokoxboss` or `/gokoxbossguide`

See `GokoxBossGuide/README.txt` for install notes and chat shortcuts.

### GokoxAH (v3.11.0)

Auction House helper for Wrath with Buy, Sell, Post All, My Auctions, Flips, and Craft Profit tabs. The core loads on demand.

- Resizable, compact tables; market scans and pricing tools for buying, selling and flipping
- Smart Craft Profit scan of 50 curated raid and profession-leveling recipes across all professions; optional full fixed-output recipe catalog
- Calculates estimated reagent costs, net profit after the 5% Auction House cut, and profit margin; checks listing depth and shows profession requirements
- Vendor Flips includes 149 tradeable candidate items, vendor location/access/stock details, TomTom waypoints, and individually resizable columns. Listing prices are estimates, not guaranteed sales.
- Open the Auction House or use `/gah` / `/gokoxah`; install both `GokoxAH` and `GokoxAH_Core`.

### GokoxRotation (v1.1.8)

Passive PvE rotation helper for **Fury Warrior, Retribution Paladin, Frost DK, Unholy DK, Balance Druid, and Fire Mage (TTW / Frostfire)**. Each spec is loaded on demand; the shared addon never casts spells for you.

**Features**
- Adjustable 3–5 rolling spell icons, a gold next-spell glow, and an offensive cooldown strip
- Live proc, disease/DoT, rune, mana, and cast-time recommendations; optional smart AoE and burst timing
- Keybinds, cooldown numbers, GCD sweep, adjustable opacity and size, automatic position lock in combat
- Optional Skada-linked DPS Coach after confirmed boss kills, with specific recommendations based on observed casts, resource caps, proc usage and cooldown downtime
- Separate class cooldowns, persistent equipment icons, and passive proc timers for supported trinkets, engineering gloves, tailoring cloaks, weapon enchants/runeforges and Shadowmourne; glow indicates active effects, with estimated internal cooldowns labeled separately
- Adjustable visibility, equipment/proc toggles, minimap and Hub settings access

**How to use:** `/grot options`, `/grot show`, `/grot status`, `/grot report`. Install all seven Rotation folders and restart WoW. Skada is optional for the Coach. The six rotation modules have passed simulated Wrath API tests; verify new spec behavior in live Warmane raids.

**In-game screenshots (Retribution, earlier five-icon build)**

![Rotation queue in game](docs/rotation/queue.png)

![Rotation options in game](docs/rotation/settings.png)

### GokoxAlts (v1.0.1)

Account-wide character snapshots with a compact raid-by-character lockout grid on minimap hover.

- Shows 10/25-player lockouts and reset times; unknown or stale snapshots are clearly marked
- Tracks recorded gold, currencies, professions and bags across characters; bank data is captured when opened
- Log in to each character once to capture its snapshot. Open with `/galts` or the minimap icon.

### GokoxDBMHints (v1.0.0)

Standalone **DBM-Warmane** companion for Icecrown Citadel. Adds one short effect and action line below DBM's existing warnings; does not change DBM's native text, sounds or timers.

- 129 hints covering all 12 ICC bosses and trash, with role-aware instructions and difficulty-specific damage estimates where verified
- Personal/special warnings take priority, and the subtitle follows the original warning's position and duration
- Requires `DBM-Core` and `DBM-Icecrown`. Try `/gdh test`, toggle with `/gdh on` or `/gdh off`, and check compatibility with `/gdh status`.

### GokoxHub (v1.2.1)

One draggable minimap folder for Gokox addons. Left-click opens a list of installed Gokox addons and launches each one through its own slash command. Right-click drag moves the icon.

**Features**
- Single minimap button that can hide the other Gokox minimap buttons
- Loads Load on Demand cores such as `GokoxBossGuide_Core` when you launch that addon
- Rotation launcher opens GokoxRotation settings without loading unrelated spec modules
- Resizable window; position and size are saved

**Slash commands**
- `/ghub` or `/gokoxhub` — toggle the addon folder
- `/ghub minimap` — show or hide the minimap button
- `/ghub reset` — reset the minimap icon and window
- `/ghub help` — list commands

## Installation (WotLK 3.3.5a)

1. Download or clone this repository.
2. Copy the addon folders into your game directory:

   `World of Warcraft/Interface/AddOns/`

   You should end up with:

   ```
   World of Warcraft/Interface/AddOns/GokoxBiSTracker/GokoxBiSTracker.toc
   World of Warcraft/Interface/AddOns/GokoxLootHistory/GokoxLootHistory.toc
   World of Warcraft/Interface/AddOns/GokoxACPModern/GokoxACPModern.toc
   World of Warcraft/Interface/AddOns/GokoxAutoSpam/GokoxAutoSpam.toc
   World of Warcraft/Interface/AddOns/GokoxAutoSpam_UI/GokoxAutoSpam_UI.toc
   World of Warcraft/Interface/AddOns/GokoxDeathRecap/GokoxDeathRecap.toc
   World of Warcraft/Interface/AddOns/GokoxDeathRecap_UI/GokoxDeathRecap_UI.toc
   World of Warcraft/Interface/AddOns/GokoxRaidBrowser/GokoxRaidBrowser.toc
   World of Warcraft/Interface/AddOns/GokoxRaidBrowser_Main/GokoxRaidBrowser_Main.toc
   World of Warcraft/Interface/AddOns/GokoxBossGuide/GokoxBossGuide.toc
   World of Warcraft/Interface/AddOns/GokoxBossGuide_Core/GokoxBossGuide_Core.toc
   World of Warcraft/Interface/AddOns/GokoxAH/GokoxAH.toc
   World of Warcraft/Interface/AddOns/GokoxAH_Core/GokoxAH_Core.toc
   World of Warcraft/Interface/AddOns/GokoxAlts/GokoxAlts.toc
   World of Warcraft/Interface/AddOns/GokoxDBMHints/GokoxDBMHints.toc
   World of Warcraft/Interface/AddOns/GokoxHub/GokoxHub.toc
   World of Warcraft/Interface/AddOns/GokoxRotation/GokoxRotation.toc
   World of Warcraft/Interface/AddOns/GokoxRotation_Fury/GokoxRotation_Fury.toc
   World of Warcraft/Interface/AddOns/GokoxRotation_Ret/GokoxRotation_Ret.toc
   World of Warcraft/Interface/AddOns/GokoxRotation_Frost/GokoxRotation_Frost.toc
   World of Warcraft/Interface/AddOns/GokoxRotation_Unholy/GokoxRotation_Unholy.toc
   World of Warcraft/Interface/AddOns/GokoxRotation_Balance/GokoxRotation_Balance.toc
   World of Warcraft/Interface/AddOns/GokoxRotation_Fire/GokoxRotation_Fire.toc
   ```

3. Fully exit and restart WoW after installing or updating these addons, especially when new folders or TOC entries are added.
4. Enable the addons on the character select AddOns list. Enable `GokoxBiSTracker` as well if you want BiS/ALT tagging in loot history. Enable **Skada** for Death Recap. Keep the Load on Demand folders (`GokoxAutoSpam_UI`, `GokoxDeathRecap_UI`, `GokoxRaidBrowser_Main`, `GokoxBossGuide_Core`,  `GokoxAH_Core`, and all six `GokoxRotation_*` modules) enabled. The Rotation DPS Coach can also read Skada combat data.


The latest updated builds have passed simulated Wrath API tests. Live Warmane verification is still recommended for new features and server-specific behavior. GokoxDBMHints also requires the matching DBM-Warmane callback API; see its README for compatibility and preview commands.
