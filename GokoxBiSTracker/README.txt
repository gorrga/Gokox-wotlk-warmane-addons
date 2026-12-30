Gokox BiS Tracker v2.11 - WoW 3.3.5a (Warmane)

INSTALL
  Unzip so you get:  Interface\AddOns\GokoxBiSTracker\GokoxBiSTracker.toc
  Restart the game (or /reload if the folder was already there).

USE
  Inspect someone       -> panel opens on the right of the Inspect window
  Press C (Character)   -> panel opens on the right of your Character window
  /gbis                 -> your own gear
  /gbis target          -> inspect your current target
  /gbis auto            -> turn the panel on Inspect on/off
  /gbis char            -> turn the panel on Character (C) on/off
  "Change spec" button  -> left-click cycles spec lists, right-click = auto-detect again
  Drag bottom-right     -> resize the panel (width is saved)
  Hover a row           -> BiS item tooltip + source;  Shift-click = link it in chat

HEADER (big & clear)
  Name – Spec
  Avg iLvl   GearScore   BiS X/Y (Z%)   N:a  ALT:b

TABLE LAYOUT
  Slot | Item I have now          | Status | BiS Item                    | Source
  -----|--------------------------|--------|-----------------------------|---------------
  Head | Sanctified Lightsworn... | BiS    | Sanctified Lightsworn...    | Tier 10.5
  Neck | Penumbra Pendant (271)   | N      | Penumbra Pendant (284)      | Ruby Sanctum

STATUS
  BiS  = wearing the exact BiS item (heroic version)
  N    = wearing the same item but a lower version (e.g. normal instead of heroic)
  ALT  = wearing one of the listed alternatives
  --   = missing

DATA
  Data.lua holds the ICC 25H / Ruby Sanctum 25H / ToGC 25 BiS lists for all 31 specs,
  taken from the "RS" phase of BiS-Tooltip Renewed (MIT, github.com/ggb00/BistooltipRenewed),
  see LICENSE-data.txt. Edit an item ID in Data.lua to change a slot.

CHANGES 2.11 (transmog-aware gear)
  Own gear and Inspect share the same actual equipped-item resolver. Waits for
  Blizzard's inspect reply before reading gear; checks the inventory ID, the
  equipped slot tooltip and item-level evidence, and excludes a known
  appearance ID on clients that expose GetInventoryItemTransmog. The same
  resolved item drives BiS matching, GearScore and average item level.
  Unconfirmed slots show ? and totals avoid misleading partial scores.
  /gbis gear prints every resolved slot and its source IDs for troubleshooting.
  Mock tests cover this behavior; verify with real Warmane transmog in-game.

  Lower-rank matches also use exact counterpart IDs derived from the
  WotLK item_template dataset (AzerothCore), not the displayed names.
  Normal ranks remain N, never BiS; listed alternatives stay ALT.
