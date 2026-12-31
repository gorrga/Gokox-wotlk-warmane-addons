# Gokox FPL v1.0.0

A lightweight, Android-first fantasy football dashboard and transfer planner. Independent personal project, not affiliated with the Premier League or FPL.Live.

**[Open Gokox FPL](https://gokox-fpl-matchday.sparsecondor1024.chatgpt.site)** — owner's private hosted app; sign-in/access required.

**[Open public GitHub Pages demo](https://gorrga.github.io/Gokox-wotlk-warmane-addons/)** — fictional sample data, available without login.

## Run the demo locally
Download this folder, install Python 3 if needed, and from this folder run:

```sh
python -m http.server 8000 --bind 127.0.0.1 --directory dist
```

Open http://127.0.0.1:8000. On Android, an HTTPS deployment supports Chrome's Install app / Add to Home screen when the browser and host permit. No APK is required. The app uses a versioned service worker for local offline caching; it does not poll in the background. Clear site data to remove cached snapshots.

## Features
- Compact pastel pitch, player history and next fixtures; sortable, resizable statistics.
- GW19 through GW24 illustrative forecasts, 1–5 gameweek planning, form blending (0/25/55%), exact joint Smart Replace (1–3 outgoing players), editable sale values, budget, captain and vice recommendations.
- Mini-league standings, historical effective ownership, impact/threat tables, auto Protect/Chase mode, nearest rival or whole league, projected differential swings and captain strategy.
- Mobile tab scroll preservation, gestures, native Back, reduced motion, installable web app metadata, standalone icons.

## Data, privacy and accuracy
This public repository includes **fictional demo players, teams, managers, league standings and forecasts** generated deterministically by `generate-demo.py`; no personal snapshot, account IDs, credentials, fetched predictions or third-party logos. Demo numbers are not real football statistics or advice. The owner's hosted version uses a private dated snapshot. Current release does **not** perform live polling, arbitrary team imports, push notifications, or automated transfers. Actual live updates and multi-provider predictions require authorized data feeds. Do not redistribute third-party data or embed authentic credentials. FPL's terms apply.

Strategy uses xP × (own scoring multiplier − mean verified rival scoring multiplier). Opponent ownership is the last completed GW, not a claim about hidden future lineups. Protect favors higher rival EO and Chase lower EO among eligible captain candidates within 1 xP of the raw leader. Watchlist is not a budget-checked transfer plan.

## Build and validation
The bundled static demo works without build tools. Regenerate using Python (Pillow, NumPy and SciPy):
```sh
python generate-demo.py
python compute_form_plans.py
node test-demo.js
```
Credits: Fantasy Premier League scoring concepts, and the broader FPL forecasting/community ecosystem. The public data here is generated solely for demonstration; the owner-private prototype credits its snapshot sources in Settings. Developed under Gokox with ChatGPT assistance.


## Load your real team privately (v1.0.1)
The hosted GitHub Pages app can import a private Gokox snapshot JSON on Home or Settings. Select the supplied file once; team, players, predictions, historical statistics and leagues load locally and persist in this browser. The file is not uploaded to GitHub or any server. Search imported teams by name or entry ID; arbitrary live lookup requires authorized data. Use Update snapshot for a newer file or Remove local snapshot to delete saved data. Club-code badges are original illustrations.


## Automatic player statistics (v1.0.2)
Latest stats uses published FPL Core Insights gameweek and cumulative playerstats CSV, updated twice daily by its maintainer. Cached results refresh on app open/return after six hours, or manually. Shows gameweek, provisional/final status, check time, form, GW and season points, prices, ownership, season goals/assists/minutes, and single-source baseline xP. Search all players or your imported team. No manager ID, account credentials or cookies are sent to this data source. Team and mini-league standings and the planner remain the imported snapshot, not live. Automatic live manager/league/picks and multi-provider projections need a permitted complete connection.


## PIN lock and private connection (v1.0.3)
An authorized private app can transfer an AES-GCM encrypted snapshot to this app using an exact-origin, nonce-bound browser postMessage handoff. The PIN is not transferred or stored, the encrypted record stays in the browser, and a new app load requires unlock. A short PIN is local privacy convenience, not server authentication. An encrypted .gokox backup can be imported using the file chooser. No private snapshots, PINs or credentials are committed.


## Temporary matchday sync (v1.0.4)

Home and Leagues include Matchday sync. Confirm each manager’s squad once per gameweek after the deadline, then calculate provisional mini-league standings locally from manually supplied unmultiplied player points or the existing twice-daily published player statistics. No FPL game requests or automated authentication. Missing squads or scoring points never produce a complete ranking. Autosubs and captain fallback are calculated only after the gameweek is complete and minutes are available for all 15 players. Personal GitHub mode saves updates in device-local encrypted storage using the existing PIN; demo mode is session-only and never mixes real statistics with fictitious players. Edit my GW19 team updates your private planner without making official transfers. Price and budget estimates use the snapshot and can be corrected in Smart Replace. The live manager feed remains pending provider permission.


## Android direct connection (v1.0.5)

The private app opens its GitHub counterpart directly with a compact encrypted snapshot in a temporary URL fragment, without popups or cross-tab communication. The receiving app strips the fragment, holds only ciphertext pending PIN verification, and replaces the existing vault only after successful decryption and snapshot validation. The PIN is not part of the link; no private dataset is committed or sent to GitHub's server. An encrypted download/import fallback remains available. Do not share transfer links. A short device PIN is a convenience rather than strong protection.


## Remember this device (v1.0.6)

The one-tap private transfer now uses a random, device-local unlock key instead of asking the owner to type a PIN. The receiving page immediately strips the one-time fragment, validates the snapshot, and stores its encrypted record and device key locally. The app opens directly from GitHub Pages without ChatGPT Plus; it does not publish any personal snapshot to GitHub. Anyone with access to this unlocked browser can see its saved data. Legacy PIN backups can be unlocked once and migrated; the new portable backup contains what is needed to restore it without a PIN, so keep it private. Download the backup before removing browser storage. Live FPL manager/league data remains dependent on a permitted independent data provider; the existing published player stats and manual matchday entry continue to work without ChatGPT.


## Independent live football feed (v1.0.7)

SportScore's [free football developer API](https://sportscore.com/developers/football-api/) supplies Premier League match scores, available goal/card/substitution incidents and lineups. The app checks every 60 seconds while open, uses longer cache intervals for settled or future dates, and includes visible [Powered by SportScore](https://sportscore.com/) attribution under its [terms](https://sportscore.com/developers/terms/). No API key, FPL login, ChatGPT service, or manager data is sent to the provider. My XI and confirmed Matchday squads display partial fantasy-event estimates separately from FPL scores. Missing BPS, FPL-specific assists, saves, defensive contributions and delayed or unverified data mean these estimates must not be treated as official points or rankings. Existing published player statistics/manual imports remain the FPL points source. No raw provider responses are published to GitHub; only a limited device-local cache is kept. Live updates require the app open and an internet connection.


## No lock screen (v1.0.8)

The obsolete PIN/lock screen has been removed altogether. Older encrypted snapshots without a remembered device key can be replaced by the direct reconnect link in the private app. The app never asks for a PIN; it accepts the new portable backup or opens the remembered device snapshot directly. Opening the private setup link can initiate the new encrypted transfer automatically; no manager dataset is published to GitHub.
