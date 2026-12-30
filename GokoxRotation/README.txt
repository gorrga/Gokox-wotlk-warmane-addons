GokoxRotation 1.1.8 - WotLK 3.3.5a / Warmane
Extract ALL SEVEN folders from the ZIP directly into Interface/AddOns (do not
nest the six child folders inside GokoxRotation). Enable all seven entries.
Completely restart WoW after first installing this version so the client
recognizes the new addon folders. /grot help
Supported max-level single-target raid DPS specs: Fury Warrior, Retribution
Paladin, dual-wield Frost DK, Scourge Strike Unholy DK, Balance Druid
and Fire Mage (TTW / FFB). Automatically
detects active talent tree. Advice only; does not cast spells or send input.

The highlighted LEFT icon is the next recommended action. The remaining icons
are forecasts, recalculated on actual successful casts, current cooldowns,
runes, power, own diseases, glyphs, and known procs. They can change rather
than blindly following a sequence. Empty or dim slots mean wait/no reliable
recommendation in the next few seconds. Heroic Strike is an on-next-swing
queue, not a GCD spell; the adviser observes manual queueing. No hardcast
proc-only spells based on an invented proc. Future procs/swing rage and
raid mechanics cannot be predicted exactly.

The smaller bottom row shows known offensive cooldowns: green ready, gold
active, gray with timer while cooling down. Summoned Gargoyle/Army active
status is estimated from the last successful summon, not guaranteed uptime.
Use actual encounter timing, movement, assignments, and judgement.

Right-click an icon or /grot options to adjust opacity (20–100 percent) and
icon size, with settings saved automatically. /grot opacity 65 sets 65 percent.
Drag to move while unlocked; resize at the lower-right grip. /grot lock
or /grot unlock. /grot preview shows the strip without combat.
 /grot show | hide | reset | combat (toggles combat-only mode)
No idle polling outside the selected visibility mode / preview. No protected actions.

Sources: see the four module Lua files for Warmane 3.3.5a raid priority guides and
spell database references. Advice is a conservative priority, not a guarantee
of optimal DPS with all gear, talent variants, glyphs or encounter phases.
Mock event/rotation/UI tests passed (Lua 5.4 parser, Wrath-shaped API mocks).
Actual Warmane client, latency, proc timing, and visual fit must be tested
in-game. The addon uses WoW Lua 5.1-compatible syntax and legacy APIs.

v1.0.2 rotation refinements (Warmane 3.3.5a single-target):
- Ret with 2p T10: Divine Storm whenever ready (including consecutive resets),
  then Crusader Strike, Judgement, Hammer of Wrath, fillers. Low mana shifts
  Judgement ahead of Crusader Strike, but not a ready Divine Storm.
  Pre-T10 retains ordinary FCFS priority; wings are off-GCD.
  https://forum.warmane.com/showthread.php?page=22&t=325565
- Frost with Glyph of Disease: Icy Touch + Plague Strike at pull; Pestilence
  refreshes both before expiry. After a miss/expiry, only reapply the missing
  disease. Without the glyph Pestilence cannot refresh the primary target.
  https://forum.warmane.com/showthread.php?p=2854438&t=349828&viewfull=1
  https://wotlkdb.com/?spell=63959
- Unholy: Icy Touch and Plague Strike individually on expiry, never Pestilence
  for single-target refresh (even if glyphed). Epidemic affects predicted
  disease duration; actual debuffs are read each update.
  https://forum.warmane.com/showthread.php?t=349829

v1.0.3 display transition:
- A successful cast matching the highlighted recommendation rolls the
  confirmed next icon toward the left in 120ms; the used icon fades and the
  replacement enters from the right. Icons remain clipped inside the panel.
- If live priorities diverge, the queue snaps immediately to the new advice.
  A confirmed cooldown reset (including Divine Storm) interrupts a roll.
  No action is delayed until animation completion. Resizing, target changes
  and hiding the panel cancel animations. Opacity and positioning are unchanged.


v1.0.4: true load-on-demand
- GokoxRotation is the lightweight shared launcher, UI and saved settings.
- Child addons GokoxRotation_Fury, _Ret, _Frost, _Unholy each have
  LoadOnDemand: 1 and depend on the shared addon. Only the currently selected
  supported class/talent tree is requested via Wrath's LoadAddOn API.
- Unsupported classes/trees do not load any rotation module or subscribe to
  high-frequency combat events. Dual-spec changes select/load the new module
  automatically. If combat blocks loading, retry after leaving combat.
- WoW cannot unload already-loaded modules until a UI reload. After a switch,
  the previous module remains inert in memory until /reload; only the current
  spec is used. Saved position, opacity, animation and rotation logic unchanged.

v1.0.5: three independently optional features, per character
- AoE mode: Auto / Single Target (off) / Forced AoE. Auto uses recent personal
  melee and confirmed local-cleave combat-log contacts on Wrath (not modern
  nameplate distances), expires old contacts and removes dead enemies. Use
  Single Target when assigned to tunnel a boss; Forced AoE assumes >=3 targets.
- Smart burst: short, bounded holds for real Bloodlust/Heroism, relevant
  trinket procs, on-use trinket availability and observed vulnerability windows;
  estimated target health trend avoids deliberately losing an extra use.
  Each hold is finite. H on the small ready cooldown icon means Hold; hover
  for the reason. Not an exact encounter phase predictor. Off restores the
  previous boss cooldown priority. It never activates a spell or item.
- Keybinds + GCD: verified action key on each large icon, including current
  bar page and supported addon bindings; unknown/ambiguous bindings are blank.
  The highlighted recommendation shows a sweep for an actual GCD/cooldown,
  not speculative future readiness. Toggle off removes both key labels/sweep.
- Right-click the panel for the three toggles and existing layout controls.
  /grot aoe auto | single | aoe
  /grot burst on | off
  /grot keys on | off
  Feature choices persist in GokoxRotationCharacterDB; size, opacity and
  position retain the older account-wide GokoxRotationDB.
Research and implementation references:
  https://worldofwarcraft.blizzard.com/en-us/news/24205457
  https://www.curseforge.com/wow/addons/maxdps-rotation-helper
  https://github.com/saranwrap04/Hekili
  See individual Lua modules for Wrath-specific spell data and priority guides.

v1.0.6 - first-run setup and robust live spec loading
- Queries the confirmed active Wrath talent group explicitly, retries
  delayed talent information on spellbook events and a short startup timer,
  and recognizes learned class-specific signature spells if talent data is
  unavailable. No Warrior fallback icons on other classes or missing modules.
  /grot status prints detected class, talent group, points and module errors.
- Opens settings automatically once per character on first launch of this
  version, displays the detected spec, and previews appropriate icons only.
- When a real target exists, preview mode still uses the live recommendation
  and 120ms slide/fade on successful casts; procs still update immediately.
- Lock position/size remains a saved choice. Drag, resize grip, icon-size
  slider and position reset are always locked during combat, with previous
  preference restored on leaving combat. No protected spell actions.
- Replace all seven addon folders from this ZIP and restart the game. If
  active spec still fails, send the full /grot status line.
Reference: https://github.com/wowgaming/3.3.5-interface-files/blob/main/TalentFrameBase.lua

v1.0.7 - minimap launcher
- Left-click the crossed-swords minimap icon to open/close full display
  settings (including size, opacity, AoE, bursts, keys, and position lock).
- Right-click for a native Wrath menu: display settings, rotation on/off,
  combat-only mode, AoE, burst, keybind/GCD, lock, preview, reset, status,
  and hide icon. /grot minimap restores a hidden icon.
- Drag the icon around the minimap when unlocked and out of combat; angle is
  saved. Combat automatically blocks movement. Settings can be opened even
  when rotation advice has been disabled without re-enabling it.
- Supported specs and detected-but-missing modules show the launcher;
  unsupported classes/specs remain inactive. No new combat polling.

v1.0.8 - DPS Coach
- Toggle DPS Coach independently per character from display settings or
  minimap quick menu; /grot coach on|off. Default on. /grot report reopens
  the most recent saved boss report.
- After combat ends on a confirmed boss kill, wait briefly for Skada to
  finalize its matching segment. Read Skada damage, DPS (its time measure
  when available), duration and damage rank; never alter/reset Skada.
  Supports original player tables and Revisited actor tables.
- A Skada confirmed boss success can identify a kill while targeting an
  add. Otherwise use direct death of a witnessed worldboss/skull target.
  No automatic popup after wipes, ordinary trash or training dummies.
- Separate sampled feedback: DK Frost Fever/Blood Plague uptime, Ret
  Vengeance/Corruption 5-stack uptime, rage/RP cap time, offensive
  cooldown casts and observed ready-and-usable seconds. Ready seconds are
  coaching hints, not a guarantee a cooldown should always have been used.
- Without matching Skada data use player's own combat-log damage divided
  by combat duration (pets excluded), clearly labeled; no invented rank.
- Keep only the last summarized report per character. No automatic casts,
  no external logging, no new polling on unsupported specs. Tracking is off
  when Coach is disabled. It works with the rotation strip hidden.

- Visibility can be Always, Combat only or Hostile target only. Select it
  in settings/minimap or /grot visibility always|combat|target. The always
  visible strip shows empty slots when no hostile target is selected.

v1.0.9 visual polish
- Rounded, thin beveled icon border with bright silver future icons and
  gold next-ability outline; reduced background emphasis.
- Large outlined green countdowns show actual spell cooldowns and any
  short forecast wait; ready icons have no unnecessary timer. Unavailable
  spells desaturate subtly. Smaller cooldown row retains ready/active/hold
  distinctions. Keybinds, GCD sweep, size, transparency, rolling transition,
  position, Coach, visibility and rotation rules are unchanged.
- Media/IconBevel.tga is an original uncompressed 64x64 32-bit UI texture.
  Keep it in the GokoxRotation folder when installing the ZIP.

v1.0.10: stronger next-spell golden glow
- A single soft, steady additive halo surrounds the current recommendation,
  scales with the icon size, follows the first rolling icon and disappears
  when there is no valid recommendation. No flash, no glow on upcoming
  spells or old cast ghosts, no changes to priorities or settings.
- Media/NextGlow.tga is an original 128x128 32-bit uncompressed texture.


v1.0.11: adjustable 3–5 spell queue
- Default five icons, selectable 3/4/5 in the display settings or minimap
  quick options, or /grot queue 3|4|5. Saved together with other layout choices.
- Rolling animation and viewport, resize bounds, gold halo and cooldown
  labels adapt to the selected queue length. Extra slots are cleared/hidden
  when shortened. As before, an empty slot means no reliable forecast.
- Changing the queue width requires unlocked position/size and out-of-combat.
- Live class/spec priorities, cooldown row and all features are unchanged.
  Extended-forecast simulation handles optional glyph-dependent aura values
  safely without inventing a disease refresh.


v1.1.0: Balance Druid, Fire Mage, faster updates
- Six independent 3.3.5a class/spec LoD modules; only active rotation is
  loaded, including Balance and Fire with actual Eclipse/Hot Streak,
  no DoT clipping, raid debuff checks, movement and AoE.
- Real hard-cast and channel end times feed the forecast; interrupted casts
  snap back to live state. Network latency provides a bounded scheduling lead,
  not fictitious proc or cooldown readiness. Relevant aura/resource/rune
  events coalesce at ~30ms, casts and resets update promptly, stable polling
  slows to 240ms (idle 700ms), and cooldown/spellbook snapshots are reused.
- Stronger (~10%) next-spell halo, no change to icon size or animation.
- Caster cooldown strip, spellpower-aware smart burst, clustered AoE evidence
  and Coach reports for Moonfire/Insect Swarm, Eclipse and Living Bomb.
- All six module and combined mocked Wrath tests pass. New specs still need
  live Warmane encounter validation; no automated inputs or game actions.

Sources: original 3.3.5 FrameXML cast-time and event conventions:
https://github.com/wowgaming/3.3.5-interface-files
See Balance.lua / Fire.lua for the Warmane rotation guide references.

v1.1.1 - actionable DPS Coach
- Same passive rotation and boss-kill/Skada behavior. The three strongest
  observed improvement opportunities are ranked by sample duration or proc
  count, not estimated lost DPS. Details include usable priority delays,
  actual casts, unused natural proc expirations (Bloodsurge, Rime and Hot
  Streak), resource caps, disease/DoT gaps and cooldown ready time.
- Delay tracking excludes active GCDs/casts, movement, invalid range,
  target switches, discontinuous samples and a 0.6 second reaction grace.
  Encounter mechanics and deliberate cooldown holds can justify delays;
  opportunities are not a guaranteed number of missed casts.
- Minimal row layout with independently saved opacity, movable placement,
  width resize (bottom-right grip; height follows content), Lock toggle,
  combat movement/resize guard. /grot report reopens the last report;
  /grot coach on|off still controls tracking.
- Mocked Wrath tests cover six specs, observation gaps, proc expiry vs
  consumption, and saved report window controls; live verification pending.

v1.1.2 - equipment cooldowns and passive procs
- Independent Equipment CDs / Active procs toggles (default on), from
  display settings, minimap quick menu or /grot equipment on|off and
  /grot procs on|off. Class cooldowns retain their existing behavior.
- Automatically recognize equipped offensive on-use trinkets and engineering
  glove enchants; use actual inventory cooldowns and active player buffs.
  No item activation, estimated internal cooldown, or passive-trinket use
  button. Unknown/disabled cooldowns are not falsely marked ready.
- Active trinket, Lightweave/Swordguard, weapon enchants and runeforges,
  including owned Razorice target stacks. Shadowmourne: Soul Fragment
  count and Chaos Bane duration only when equipped. Stacking proc icons
  show the stack count, with remaining duration in the tooltip.
- Compact separated groups below the same five-spell queue; if many
  procs overlap, wrap the lower row instead of widening the queue.
  No extra labels in-game. Gold active border, actual remaining timers.
- Numeric item/enchants and spell IDs: AzerothCore WotLK item_template.sql
  https://github.com/azerothcore/azerothcore-wotlk/tree/master/data/sql/base/db_world
  and 3.3.5a Spell/SpellItemEnchantment SQL from
  https://github.com/wowgaming/client-data/releases/tag/dbc_sql_v1
  including explicit scripted variable trinket effects. Local data is not
  a guarantee of private-server-specific item scripts or custom items.

v1.1.3 - equipment detection compatibility
- Accept missing/blank enchant fields, and fall back to the actual equipped
  item spell and a private inventory tooltip scan for verified offensive
  on-use effects and enchants. Fall back to real item cooldowns if the
  inventory cooldown query is disabled, and recognize Hyperspeed from its
  observed player aura when glove metadata is missing.
- Normal/heroic sibling aura compatibility; allow real known active procs
  that have no client expiry timestamp (gold icon, no invented timer).
  An actual known aura from an unrecognized equipped trinket is labeled
  source unverified. Shadowmourne still requires its equipped item ID.
- A settings-only gear count distinguishes detected sources from active
  procs. /grot gear (or minimap > Gear diagnostics) prints item/enchant IDs,
  recognized effects and active state; inactive passives remain hidden.
- Read-only Wrath mock tests cover missing links/tooltip data, alternate
  aura IDs, unavailable cooldown API and proc expiry; live validation needed.

v1.1.4 - persistent trinkets and weapon procs
- Both equipped trinkets remain visible beside engineering gloves, even
  when passive or unknown/static. Active effects show their actual timer
  and gold border. Inactive passives are grey, never falsely "Ready".
- Amber timer = estimated internal cooldown since a real observed proc.
  Derived from the matching equipped item spell in AzerothCore spell_proc
  (45 verified references, DBW 105s, STS 45s):
  https://github.com/azerothcore/azerothcore-wotlk/blob/master/data/sql/base/db_world/spell_proc.sql
  Warmane scripts can differ; the timer is an estimate and never starts
  from a fictional proc. Unknown/unobserved ICDs remain blank.
- Equipped weapon enchants/runeforges stay in the separate proc group
  while waiting. Identical dual-wield enchants merge; observe active
  copies and longest actual timer. Shadowmourne switches from 0/actual
  Soul Fragments to Chaos Bane while active. Other transient gear proc
  icons still show while active only.
- Independent Equipment CDs and Gear procs switches in settings and the
  minimap menu, /grot equipment and /grot procs. /grot gear diagnostics
  remain available. Existing spell queue, glow and Coach unchanged.
- Update all seven folders; when installing new Lua files or TOC changes
  on the 3.3.5a client, fully exit/restart WoW instead of only /reload.

v1.1.5 - single trinket icons and double-proc indicator
- Known active trinket procs and estimated ICDs stay on their equipped
  trinket icons. No duplicate aura icon appears beside the weapon procs,
  including supported normal/heroic variants. With Equipment CDs disabled,
  Gear procs can still show active-only trinket effects independently.
- A merged dual-wield Berserking icon shows a small ×2 badge only while
  both actual procs overlap. Its countdown remains the longest remaining
  active duration; the badge clears when one proc expires or is removed.
- Existing rotation queue, settings, cooldowns and proc tracking preserved.

v1.1.6 - DPS Coach crash fix
- Wrath may return nil for an empty FontString and zero for its text height.
  Coach now measures the intended text and safely normalizes incomplete
  saved advice, so boss reports without measured advice render normally.
- Missing partner uptime/cooldown fields in older reports display ? rather
  than fabricated values. Existing tracked metrics and UI remain unchanged.
- Regression reproduces Coach.lua:355 on the old build with Wrath-shaped
  empty text APIs, then verifies boss kill, fallback report and reopen.

v1.1.7 - Active cooldown and proc halo
- Active real class buffs, trinket uses/procs, engineering and weapon
  effects now have a soft gold halo (55% of the main spell glow).
- Inactive/ready/cooldown/estimated ICD/standby icons do not glow; cast-only
  summon duration estimates do not glow without a verified active aura.
- Resize anchors scale with the lower icons. Hidden/reused rows clear halos.
  Existing timers, colors, dual Berserking badge, queue and Coach preserved.

v1.1.8 - Fine visual tuning
- Main suggestion and active cooldown/proc halos have 15% wider spread.
- Lower-strip icon and group spacing increased by 10%, including wrap
  row spacing; main spell spacing and panel width remain unchanged.
- Timers, badge, lock settings, rotation priorities and Coach unchanged.
