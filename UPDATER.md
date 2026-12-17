# PriceLookup Updater 1.0.1

Hourly auction house prices for the PriceLookup addon, without scanning.
Made by DYC3. Data by Umbral Market - https://umbralmarket.com/forever
Download the newest version: https://github.com/DYC3Y/PriceLookup-Updater/releases/latest

## What it does
WoW addons can't use the internet, and they only read their files when the game loads the interface (at login or /reload). This small Windows program does the downloading for PriceLookup:

1. Once an hour it asks Umbral Market's free price API for your auction house's prices (one request, about 0.5 MB).
2. It saves them into your PriceLookup folder as UmbralData.lua.
3. In game, /reload (or PriceLookup's Reload button) loads them.

Your own scans still win whenever they're newer. Nothing is installed apart from a Windows scheduled task and a small folder in %LOCALAPPDATA%\PriceLookup Updater. No account, key or password is needed.

## Set up (once)
1. Install PriceLookup 1.11.0 or newer and /reload (or restart WoW) so it's loaded.
2. Right-click the downloaded zip > Properties > tick Unblock > OK. Then extract it anywhere (Downloads is fine).
3. Double-click Setup.bat. If Windows says it protected your PC, click More info > Run anyway.
4. Answer three questions:
   - Region: EU or US (also KR / TW).
   - Realm type: the type of realm your character plays on (PvE, PvP, RP...).
   - Auction house: Alliance, Horde or Blackwater.
5. It downloads the first batch straight away and schedules itself to run every hour, 10 to 20 minutes past (just after Umbral Market's new hourly snapshot), and when you sign in to Windows.
6. In game: /reload. You'll see "Umbral Market HH:MM" at the bottom of the PriceLookup window.

You can delete the extracted folder afterwards. The updater keeps its own copy in %LOCALAPPDATA%\PriceLookup Updater.

## Day to day
- Nothing to do. Whenever the prices in game are over an hour old, PriceLookup shows a Reload button at the bottom of its window. Hover it for details; click it (or type /reload) to load the newest prices.
- /pl umbral in game shows which auction house, how old the prices are, and whether a reload will help.

## Files in this download
- Setup.bat - choose your auction house, install, schedule. Run it again to change auction house (e.g. a new character on the other faction).
- Update now.bat - download immediately instead of waiting for the hour.
- Status.bat - shows your settings, the last download, the hourly task and the recent log.
- Uninstall.bat - asks "Are you sure?", then removes the hourly task and the updater's settings, and empties UmbralData.lua so old prices stop loading.
- PriceLookupUpdater.ps1 - the program itself (PowerShell, readable in Notepad).

## One auction house only
The updater fetches one auction house: the region, realm type and faction you picked. PriceLookup only uses those prices on characters of the matching faction (Blackwater prices are used on every character). If you play both factions, pick the one you trade on most.

## Troubleshooting
- Prices in game are always nearly an hour behind: you set up with version 1.0.1 or older, which could pick any minute of the hour. Run Setup.bat again to move the download to just after each new snapshot.
- Prices in game never update: run Status.bat. If the last snapshot is recent, just /reload in game. If the hourly task is missing, run Setup.bat again.
- "Can't save files in ...": run Setup.bat by right-clicking it > Run as administrator.
- After a PriceLookup update through CurseForge, UmbralData.lua is reset to empty. The next hourly run refills it (or run Update now.bat).
- The log is at %LOCALAPPDATA%\PriceLookup Updater\updater.log.

## Fair use of Umbral Market's data
The API is free, with a few conditions that this tool follows:
- One request per hour for one auction house (their limit is 200 per minute; Blizzard publishes about hourly anyway).
- Every request names this tool in its User-Agent.
- "Data by Umbral Market" is shown wherever these prices appear in PriceLookup, with a link to umbralmarket.com/forever.
- The prices are only for your own use. PriceLookup never passes downloaded prices to other players through price sharing. Don't upload or republish UmbralData.lua.
