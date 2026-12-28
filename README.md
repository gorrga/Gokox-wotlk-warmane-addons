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

### GokoxLootHistory (v2.2)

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
- Quick filters: All, BiS / ALT, BiS Only
- Automatic spec detection on login and dual-spec swap
- BiS / ALT badges use the selected character's spec, or your current spec for All Characters
- Raid names upgrade from a city hub to the instance, and boss names stay attached for later loot from the same kill
- Item icons, hover tooltips, Shift-click chat links, right-click announce
- Minimap button

**Slash commands**
- `/glh` — open the loot history window
- `/glh status` — show tracking status and saved raid count
- `/glh test` — inject a sample epic so you can check `/reload` persistence
- `/glh clear` — remove test entries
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

### GokoxAH (v2.2.1)

Auction House helper for Warmane. `GokoxAH` is a tiny always-loaded stub (tooltips, AH button, slash). `GokoxAH_Core` is Load on Demand and loads when you open the Auction House, open a profession window, or type `/gah`. The window opens automatically with the Auction House unless you turn that off. Keep both folders enabled.

**Features**
- Full AH scan (`getAll`) with a Warmane-safe paged fallback, chunked bulk harvest, live progress, ETA, and Stop
- Sell tab live-scans every page of the clicked bag item and fills the undercut buyout automatically
- Unpriced items are never posted from a vendor-price guess; enter Gold / Silver / Copper by hand if no AH price exists
- Soulbound, quest, conjured, account-bound, damaged, and locked bag items are never listed as sellable
- Per-realm, per-faction price history: min buyout, % change since last scan, rolling average
- Item tooltips show min buyout, last-scan change, market average, scan age, and vendor price
- Fast Sell with undercut, competing auctions, deposit, and 1-click Post / Post All
- Post Non-Cons scans and posts sellable non-consumables at a vendor-safe undercut, one hardware click per item
- Fast Buy sorted by unit buyout, with a safety prompt above market average
- Shopping lists with newline, comma, semicolon, and Auctionator `^List^"Item"` import
- Cancel-Scan highlights undercut listings and cancels the next one
- Mats vs Craft profit from the open profession window, cached per character
- Persistent price change log (newest 500) and per-item timestamped snapshots
- Invest views: dips vs average, vendor flips, biggest drops/spikes, price log, and market resets
- Scan Vendor Flips queries only vendor-item AH categories and skips Weapons, Armor, and Quest gear
- Market depth snapshots and a reset calculator with a 5% AH cut, ROI, and max-budget filter
- Price guardrails: vendor floor, bait skip, and 35% crash confirm
- Smart scans: getAll cooldown countdown, stale >24h flags, and skip-fresh batch scans

**Slash commands**
- `/gah` or `/gokoxah` — toggle the Auction House window
- `/gah scan` — full scan (Auction House must be open)
- `/gah sell`, `/gah buy`, `/gah cancel`, `/gah craft`, `/gah invest` — open that tab
- `/gah autoopen` — toggle auto-open with the Auction House
- `/gah skipfresh` — toggle skip-fresh batch scans
- `/gah vendorfloor` — toggle vendor-floor protection
- `/gah help` — list commands

### GokoxHub (v1.2)

One draggable minimap folder for Gokox addons. Left-click opens a list of installed Gokox addons and launches each one through its own slash command. Right-click drag moves the icon.

**Features**
- Single minimap button that can hide the other Gokox minimap buttons
- Loads Load on Demand cores such as `GokoxBossGuide_Core` when you launch that addon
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
   World of Warcraft/Interface/AddOns/GokoxHub/GokoxHub.toc
   ```

3. Restart the game, or type `/reload` if the folders were already present.
4. Enable the addons on the character select AddOns list. Enable `GokoxBiSTracker` as well if you want BiS/ALT tagging in loot history. Enable **Skada** for Death Recap. Keep the Load on Demand folders (`GokoxAutoSpam_UI`, `GokoxDeathRecap_UI`, `GokoxRaidBrowser_Main`, `GokoxBossGuide_Core`, `GokoxAH_Core`) enabled.
