Gokox Boss Guide 1.2.1
WoW 3.3.5a / Warmane  (Interface 30300)

Copy BOTH folders into World of Warcraft/Interface/AddOns/:

  GokoxBossGuide
  GokoxBossGuide_Core

GokoxBossGuide is a tiny always-loaded stub.
GokoxBossGuide_Core is LoadOnDemand and stays unloaded until you type /gbg,
click the minimap button, or enter Icecrown Citadel / The Ruby Sanctum.

Minimap
  Left-click the Lich King icon to load the core and toggle the guide.
  Right-click drag, or Shift-drag, to move the icon around the minimap.
  /gbg minimap         show or hide the minimap button

Slash
  Click the summary, timeline, or a phase header to post it to raid.
  Shift-click an ability row to link the spell in chat.
  Right-click posts a raid callout. Ctrl+Right-click sends a raid warning.
  Long posts are split under the 3.3.5 chat limit.

  The guide never opens by itself on pull, target, or zone.
  Open it with the minimap icon, /gbg, or /gbg show.

  /gbg                 toggle the guide
  /gbg show | hide
  /gbg lock            lock or unlock the frame
  /gbg reset           reset position and size
  /gbg live            toggle the live DBM strip
  /gbg auto            resync difficulty from the instance
  /gbg minimap         show or hide the minimap button
  /gbg 10n|10h|25n|25h
  /gbg marrowgar       (or any boss name / short alias)
  /gokoxboss
  /gokoxbossguide

Difficulty
  Auto-syncs to GetInstanceDifficulty() inside ICC or RS:
    1 = 10N,  2 = 25N,  3 = 10H,  4 = 25H
  Clicking a difficulty button is a manual override until /gbg auto.

DBM
  OptionalDeps: DBM-Core
  If Warmane DBM-Core is loaded, pull / wipe / kill / announce / timer
  events select the boss and drive the live strip.
  The addon works fully without DBM via targeting, zone, and slash.

Damage numbers are approximate 3.3.5a values. Warmane Icecrown can hit harder.
Heroic-only mechanics are marked [HC].
