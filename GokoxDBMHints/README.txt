GokoxDBMHints 1.0.0 — Warmane WotLK 3.3.5a, Icecrown Citadel

A standalone DBM companion. It adds one smaller effect + action text line
below the actual existing DBM warning. The original spell text, icons,
timers, sounds, settings and raid announcements remain untouched.
129 short hints (numeric spell-ID and specific custom alert mappings),
covering all 12 ICC bosses and ICC trash. Example:

  Pact of the Darkfallen on you
  Growing shadow pulses until links within 5 yd · STACK WITH LINKED PLAYERS

  Defile on you
  Damage makes the pool grow rapidly · DROP OUTSIDE RAID / RUN OUT

  Soul Reaper (25H)
  ~70k base shadow in 5s + boss haste · USE DEFENSIVE

Red = urgent danger; amber = mechanic/prepare; green = information.
One hint at a time, personal/special warnings take priority over normal
announcements. Hint moves with DBM's own warning position and disappears
as the original warning expires. It honors DBM disabled warning text,
dead player, kill/wipe and instance changes. No new combat-log listener.

INSTALL
Copy GokoxDBMHints into Interface/AddOns alongside existing DBM-Core
and DBM-Icecrown. Exit/restart WoW to recognize the new addon.
There is no need to replace or modify DBM. Keep existing SavedVariables.

  /gdh test             preview example (repeat to cycle; out of combat)
  /gdh on / off         enable / disable all hints
  /gdh status           report callback availability
  /gdh general off/on   toggle normal warnings' hints
  /gdh special off/on   toggle special warnings' hints
  /gdh damage off/on    toggle reliable base damage estimates
  /gdh larger/smaller   adjust subtitle size

Compatibility: DBM-Warmane by Zidras, source snapshot 2720fc0a583fa4e4c98d44d920623c645b10c16a;
the supplied ICCTrash.lua revision 20250106224658 matches the reference.
Uses the existing DBM_Announce callback (text, icon, type, spellId, modId,
isSpecial) emitted after DBM's native warning. Unknown/unsupported DBM
versions fail closed; /gdh status shows whether callback was registered.
Auto spell-ID hints are English and work regardless of localized spell
names. Custom non-ID alerts use exact English encounter-specific phrases.
Only unmitigated reference damage when the difficulty is verified; actual
damage depends on mitigation and Warmane's implementation. Follow raid
leader assignments where a mechanic has multiple viable tactics.

References (trigger IDs and callback API):
https://github.com/Zidras/DBM-Warmane/tree/2720fc0a583fa4e4c98d44d920623c645b10c16a/DBM-Icecrown
https://github.com/Zidras/DBM-Warmane/blob/2720fc0a583fa4e4c98d44d920623c645b10c16a/DBM-Core/DBM-Core.lua

Mechanic references:
https://www.wowhead.com/wotlk/guide/raids/icecrown-citadel/blood-queen-lanathel-strategy
https://www.wowhead.com/wotlk/spell=71340/pact-of-the-darkfallen
https://www.wowhead.com/wotlk/guide/raids/icecrown-citadel/the-lich-king-strategy
https://warcraft.wiki.gg/wiki/Lich_King_(Icecrown_Citadel_tactics)
https://www.wowhead.com/wotlk/guide/raids/icecrown-citadel/festergut-strategy
https://www.wowhead.com/wotlk/guide/raids/icecrown-citadel/sindragosa-strategy
https://www.mythictrap.com/en/icc/blood-prince-council

Testing: Wrath-shaped mocked native DBM frames, real callback signature,
all 13 module names, numerically declared spell warning coverage (except
phase markers), role/target/heroic branching, custom warning matching,
expiry, anchor and fade, disabled settings, preview, unsupported alerts.
Live Warmane validation remains required.
