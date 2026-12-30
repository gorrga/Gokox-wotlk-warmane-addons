GokoxLootHistory 2.5 – WotLK 3.3.5a / Warmane

- Mine replaces Clear. It shows only items actually won by the selected
  character; All Characters includes all recorded toons.
- Mine combines with All, BiS / ALT and BiS Only; it does not affect loot
  recording. The setting is remembered per logged-in character.
- Removed the delete-raid button and legacy clear/test commands.
  Existing raid and loot history is retained in GokoxLootHistoryDB.
- Install by replacing the GokoxLootHistory addon folder under
  Interface/AddOns. Do not delete WTF/SavedVariables or reset the profile.
  /glh opens history. Live testing still required.

v2.4
- BiS/ALT status, filter buttons, counters, tooltips and loot chat notices
  always refer to the currently logged-in character's class/spec, even
  when browsing an archived alt raid. Other specs no longer show N badges.
- Status column identifies the current spec. Explicit Spec preview is
  scoped to the current character; an old account-wide override cannot
  leak to another toon. Mine and all recorded history remain unchanged.

v2.5
- ICC Marks of Sanctification: eligible heroic marks are BiS if the active
  spec's list contains a heroic Tier 10 BiS piece, or ALT for alternate
  heroic pieces. Normal marks count as ALT for the upgrade path to heroic
  gear (or BiS if a normal 264 piece is explicitly listed as BiS).
- Class restrictions: Protector (Warrior, Hunter, Shaman), Conqueror
  (Paladin, Priest, Warlock), Vanquisher (Death Knight, Rogue, Mage, Druid).
  Exact normal IDs 52025-52027 / heroic 52028-52030; factual item data:
  https://github.com/azerothcore/azerothcore-wotlk/blob/master/data/sql/base/db_world/item_template.sql
- Match the currently logged-in character/spec only; rows, existing filters,
  stats, tooltip and loot chat notices all use the same logic. No changes
  to saved loot or history. Tokens are upgrade paths, not equipped items.
