# PriceLookup Updater

**Hourly WoW Forever auction house prices for the [PriceLookup](https://www.curseforge.com/wow/addons/pricelookup) addon. No scanning needed.**

A small, free Windows program. Once an hour it downloads your auction house's prices and saves them for PriceLookup. In game, `/reload` (or PriceLookup's **Reload** button) loads them.

Made by DYC3. Price data by [Umbral Market](https://umbralmarket.com/forever).

## Download

**[Download the latest version](https://github.com/DYC3Y/PriceLookup-Updater/releases/latest)**: under **Assets**, click `PriceLookupUpdater-<version>.zip`.

## Why a separate program?

WoW addons can't use the internet, and they can only read their files when the game loads the interface (at login or `/reload`). So this program does the downloading outside the game and saves the prices into PriceLookup's folder.

## Set up (once, about a minute)

1. Install **PriceLookup** (1.11.0 or newer) from CurseForge, and log in once so it's loaded.
2. Right-click the downloaded zip > **Properties** > tick **Unblock** > **OK**. Then extract it anywhere.
3. Double-click **`Setup.bat`**. If Windows says it protected your PC, click **More info** > **Run anyway**.
4. Answer three questions: **region** (EU / US), **realm type** (PvE, PvP, RP...) and **auction house** (Alliance, Horde or Blackwater).
5. It downloads the first prices straight away and then runs **every hour** by itself (10 to 20 minutes past, just after Umbral Market's new snapshot), hidden, with no window over your game.
6. In game, type `/reload`. The bottom of the PriceLookup window now shows **Umbral Market** and the time of the prices.

You can delete the extracted folder afterwards. The updater keeps its own copy in `%LOCALAPPDATA%\PriceLookup Updater`.

## Day to day

Nothing to do. When newer prices are waiting, PriceLookup's **Reload** button turns gold. Click it or type `/reload`. `/pl umbral` in game shows the status.

## What's in the zip

| File | What it does |
|---|---|
| `Setup.bat` | Choose your auction house, install, run every hour. Run it again to switch auction house. |
| `Update now.bat` | Download right now instead of waiting for the hour. |
| `Status.bat` | Your settings, the last download, the hourly task and the recent log. |
| `Uninstall.bat` | Asks first, then removes the hourly task and the updater's files. |
| `PriceLookupUpdater.ps1` | The program itself (PowerShell; open it in Notepad to read it). |
| `UPDATER.md` | These instructions. |

## Is it safe?

- It's a plain-text PowerShell script you can read. Nothing is compiled or hidden.
- It talks to one website only: Umbral Market's public price API (`umbralmarket.com`). No account, key or password.
- It writes one file: `PriceLookup\UmbralData.lua` in your AddOns folder. Its settings and log live in `%LOCALAPPDATA%\PriceLookup Updater`.
- It runs as a normal Windows scheduled task named **PriceLookup Updater**, as you, without admin rights.
- It never touches the game itself, your account or your other addons.

## Troubleshooting

- **Prices are always nearly an hour behind:** you set up with 1.0.1 or older, which could pick any minute of the hour. Run `Setup.bat` again.
- **Prices in game don't update:** run `Status.bat`. If the last download is recent, `/reload` in game. If the hourly task is missing, run `Setup.bat` again.
- **"Can't save files in ...":** right-click `Setup.bat` > **Run as administrator**.
- **After a PriceLookup update** the prices file is reset to empty. The next hourly run fills it again, or run `Update now.bat`.
- **Log file:** `%LOCALAPPDATA%\PriceLookup Updater\updater.log`.

## Fair use of Umbral Market's data

The API is free, with a few conditions this tool follows:

- One request per hour for one auction house, and every request names this tool.
- "Data by Umbral Market" is shown wherever these prices appear in PriceLookup.
- The prices are for your own use. PriceLookup never passes them to other players, and they're never bundled into a download. Please don't republish `UmbralData.lua`.

## Requirements

Windows 10 or 11 (PowerShell 5.1 is built in). WoW Forever with PriceLookup installed.
