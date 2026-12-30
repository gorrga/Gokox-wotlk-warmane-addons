GokoxAH v3.11.0 — Vendor Flips
- Separate Item and Vendor / Location columns. The vendor row includes
  map coordinates, access/reputation notes and limited vendor stock.
  Hover for full info, source price, reference stock/restock and /way.
- Click the Vendor / Location cell to set the point through installed
  TomTom's own /way slash handler; without TomTom the command is printed.
  Right-click a result to hide it from your personal scan list; use
  the Add Item box to restore it. No NPC buying or selling is automated.
- Drag any column's gold header divider to resize independently. Right
  click a divider to reset it; horizontal scrollbar appears if needed.
  Column widths are saved separately for vendor and reset views.
- Verified catalog candidates are tradeable vendor items, not guaranteed
  sales. Actual NPC price observations replace undiscounted reference
  prices; sale estimate uses current AH listings and 5% auction cut.
  Check actual demand and stock on Warmane before buying quantities.
- Existing AH features, prices, personal watchlists, craft smart scan
  and SavedVariables are retained. Replace both GokoxAH and GokoxAH_Core,
  then fully EXIT and RESTART WoW (new TOC file entry; /reload alone can
  fail to load newly listed files in the 3.3.5a client).
TomTom integration uses registered TOMTOM_WAY handler (Wrath-compatible
/way zone x y description); no new mandatory dependency.
