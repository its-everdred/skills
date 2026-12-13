---
name: steam-deck-wow-fix
description: Use for "/steam-deck-wow-fix", or when the steam-deck-wow setup.sh (World of Warcraft / WoW Forever / Battle.net on a Steam Deck) failed, stalled, or WoW/Battle.net misbehaves on a Deck afterwards. Reads the script's log, maps the failing step to a diagnosis and the exact manual fix, and gives the flag to resume with. Works from any machine; the user runs the commands on the Deck.
---

# Steam Deck WoW fix

The companion to [`steam-deck-wow/setup.sh`](../steam-deck-wow/setup.sh). The user is usually *not* running Claude on the Deck. They paste the log here, or they are SSH'd into the Deck from this machine. You diagnose the problem and hand back commands to paste into Konsole on the Deck. Never ask them to install Claude or sign into git on the Deck.

## 1. Get the log

- Path on the Deck: `~/.local/state/steam-deck-wow/setup.log`. Each run appends a block that starts with `===== steam-deck-wow <version> · <date> · args: …`. Only the **last** block matters.
- If you have shell access to the Deck (SSH or a local session), read it: `tail -n 300 ~/.local/state/steam-deck-wow/setup.log`. Also read `~/.local/state/steam-deck-wow/state.env` (saved choices: FLAVORS, ADDONS, COMPAT, COMPAT_NAME, APPID, STEAM_USER, WOW_DIR, LAUNCH_OPTS).
- Otherwise ask the user to run this in Konsole and paste the output:
  ```bash
  tail -n 200 ~/.local/state/steam-deck-wow/setup.log; echo ---; cat ~/.local/state/steam-deck-wow/state.env
  ```
- Log line prefixes: `=== Step N/8` marks the start of a step. `OK`, `ERR` and `WRN` are status lines. `RUN` is a command started under a spinner (its output follows). `ASK q -> a` is a question and its answer. `MANUAL` and `TODO` are the steps the script already printed for the user. `DRY` is a dry run, where nothing happened. The first `ERR` in the last block is usually the cause. A block with `interrupted at step N` means the user pressed Ctrl-C.

## 2. Diagnose by step

| Step | Log signature | Cause | Fix (on the Deck) | Resume |
|------|---------------|-------|-------------------|--------|
| 1 | `Running as root` | started with sudo | run it without sudo | rerun |
| 1 | `Not SteamOS` / `Not Linux` | wrong machine | run it on the Deck; `--dry-run` previews elsewhere | rerun |
| 1 | `Missing tools: …` | broken SteamOS image | Settings > System > update, or recovery repair | rerun |
| 1 | `Can't reach github.com` | offline, DNS, captive portal | connect Wi-Fi; check `curl -I https://github.com` | rerun |
| 1 | `No Steam data folder` / `No signed-in Steam account` | Steam never started or isn't signed in | open Steam and sign in once | rerun |
| 1 | `Only N GB free` | small internal drive | free space, or install the game to microSD (see "Disk" below) | continue |
| 1 | `Fetching gum … (exit …)` | gum download blocked | harmless; plain prompts are used. `--no-gum` silences it | none |
| 3 | `Couldn't look up the latest GE-Proton` / `download failed` / `checksum didn't match` | GitHub rate limit or a flaky download | rerun (cached files are re-verified). Or install with ProtonUp-Qt: Discover > ProtonUp-Qt > Add version > GE-Proton. Or pick Proton Experimental: `--rechoose --from-step 2` | `--from-step 3` |
| 3 | `Couldn't extract GE-Proton` | disk full | `df -h ~`; free space | `--from-step 3` |
| 4 | `Couldn't download the Battle.net installer` | Blizzard CDN or network | browser: https://www.blizzard.com/download (Windows installer), save as `~/.local/share/steam-deck-wow/Battle.net-Setup.exe` | `--from-step 5` |
| 5 | `Steam is still open` | user declined, or `steam -shutdown` hung | taskbar Steam icon > right-click > Exit; check with `pgrep -a steam` | `--from-step 5` |
| 5 | `Steam's config.vdf not found` / `No Steam account folder` | Steam never fully ran | start Steam, sign in, exit | `--from-step 5` |
| 5 | `Couldn't write shortcuts.vdf` / `Couldn't set the compatibility tool` | unusual VDF content; Python traceback in the log | restore if needed: `ls ~/.local/state/steam-deck-wow/backups/`, copy the newest `shortcuts.vdf.*` back to `~/.local/share/Steam/userdata/<STEAM_USER>/config/shortcuts.vdf` (Steam closed). Then add the shortcut by hand (below) | after manual: `--addons-only` |
| 6 | `Couldn't start Steam` | no `steam` on PATH, or Gaming Mode | start Steam from the desktop | `--from-step 6` |
| 6 | `Battle.net Launcher.exe didn't appear` | installer still running, failed, or was closed | see "Battle.net won't install or open" | `--from-step 6` |
| 6 | `Couldn't close Steam to point the shortcut at the launcher` | same as step 5 | exit Steam, or set TARGET/START IN by hand (below) | `--from-step 6` |
| 7/8 | `WoW isn't installed yet` | game not downloaded yet, or installed somewhere the script doesn't search | finish the download in Battle.net; for microSD or custom folders pass `--wow-dir` | `--addons-only [--wow-dir …]` |
| 7 | `Couldn't write …/Config.wtf` | permissions or a read-only SD card | `ls -l` the folder; remount the SD card | `--addons-only --retune` |
| 8 | `<addon>: couldn't fetch release info` / `download failed` | GitHub rate limit (60 req/h unauthenticated) or a renamed repo | wait an hour and rerun. If one addon always fails, check `https://github.com/<repo>/releases/latest` for a `release.json` asset | `--addons-only` |
| 8 | `<addon>: no build for <flavor> yet, skipped` | the author hasn't published one (e.g. WeakAuras on Forever or Retail) | expected; use an alternative or wait | none |
| 8 | `Kept your existing <folder>` | user declined to replace | fine; backups of replaced folders are in `backups/addons-<flavor>-<ts>/` | none |
| any | `interrupted at step N` | Ctrl-C | | `--from-step N` |

## 3. Known problems after setup

**Battle.net won't install or open** (bounces back to Steam, a blank or black window, endless "Updating Battle.net Agent"):
1. Switch Proton. GE-Proton and Proton Experimental take turns breaking with Battle.net updates. Run `--rechoose --from-step 2` and pick the other one. Proton 11 stable is a third option, set by hand in the shortcut's Properties > Compatibility.
2. For a blank or black window, add Chromium flags: `--from-step 5 --launch-options '%command% --in-process-gpu'`. Then, inside Battle.net: Settings > App > turn off "Use browser hardware acceleration".
3. If the prefix is corrupted, start over in a new prefix. Rename the old one rather than deleting it (it may hold a downloaded game): `mv ~/.local/share/Steam/steamapps/compatdata/<APPID> ~/.local/share/Steam/steamapps/compatdata/<APPID>.old`, then `--from-step 6`. The WoW folder inside the old prefix can be moved back afterwards, so nothing has to be re-downloaded.
4. Battle.net auto-login sometimes works only on the first launch after boot. Restarting the Deck fixes it.

**Add or point the shortcut by hand** (when step 5 or 6 can't edit Steam's files):
1. Steam (Desktop Mode) > Games > Add a Non-Steam Game > Browse > `~/.local/share/steam-deck-wow/Battle.net-Setup.exe`.
2. Properties > Compatibility > force `GE-Proton…` or Proton Experimental.
3. Launch it, install Battle.net, then close it. Find the launcher: `find ~/.local/share/Steam/steamapps/compatdata -iname 'Battle.net Launcher.exe' 2>/dev/null`.
4. Properties > Shortcut: TARGET is the quoted full path. START IN is the folder, without quotes.
5. Once the game is installed: `--addons-only --wow-dir "<…>/drive_c/Program Files (x86)/World of Warcraft"`.

**Disk (microSD):** in Battle.net, change the install folder to `Z:\run\media\<card>\Games\` (`Z:` is the Deck's `/`). Then run `--addons-only --wow-dir '/run/media/<card>/Games/World of Warcraft'`.

**Performance (LCD Deck):** set a 40 FPS limit in the Quick Access menu (the script sets `maxFPS 40` and preset 4). Lower to preset 3 in towns and raids. Shader pre-caching should stay on. If the game stutters after a Proton change, the shader cache is rebuilding; it settles after a few minutes.

**Controller:** pick the shortcut's Gamepad template in Steam, or a Community layout searched by "ConsolePort". In game, Options > Gamepad > Enable. With ConsolePort, run its setup wizard (`/cp`). For a Steam Input conflict, check that "Steam Input" is on for the shortcut.

## 4. Reply format

1. One line: what failed and why.
2. The numbered fix as paste-ready Konsole commands (use `~` paths, no sudo). Include the resume command with the right flag, using the same `bash <(curl -fsSL https://raw.githubusercontent.com/its-everdred/skills/steam-deck-wow/steam-deck-wow/setup.sh) <flags>` form.
3. If the log doesn't match any row, ask for the full last block. If you have shell access, `python3 -I ~/.local/state/steam-deck-wow/sdw.py` holds the script's VDF/zip helpers: `shortcut-get <shortcuts.vdf> <appid> 'Battle.net (WoW)'` and `compat-get <config.vdf> <appid>` show the current Steam state.

Never delete a prefix, `compatdata` folder, WoW folder or `AddOns` folder. Rename or back up instead. Edit Steam's VDF files only while Steam is fully closed.
