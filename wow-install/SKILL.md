---
name: wow-install
description: Use for "/wow-install", or whenever the user is installing World of Warcraft (WoW Forever / Retail / Classic) on a Steam Deck with the steam-deck-wow setup.sh, asks how far that setup got, or says it failed, stalled or WoW/Battle.net misbehaves on the Deck. First works out whether setup has started and which of its 8 steps are done, then what went wrong, then gives the exact fix and the command to resume. Works from any machine; the user runs commands on the Deck.
---

# /wow-install: WoW on Steam Deck

Companion to [`steam-deck-wow/setup.sh`](../steam-deck-wow/setup.sh). The user is usually *not* running Claude on the Deck and is typing on its on-screen keyboard, so keep anything they must type on the Deck short. Never ask them to install Claude or sign into git on the Deck.

Short commands (the script reads prompts from the keyboard even when piped):

| Purpose | Type in Konsole on the Deck |
|---|---|
| Start / continue setup | `curl -sL is.gd/deckwow \| bash` |
| Progress check (read-only) | `curl -sL is.gd/deckwow \| bash -s -- --status` |
| Resume at step N | `curl -sL is.gd/deckwow \| bash -s -- --from-step N` |
| Room for WoW? (Deck + microSD, read-only) | `curl -sL is.gd/deckspace \| bash` (or `… \| bash -s -- retail,classic`) |
| Set Battle.net's default install folder to the microSD card (Battle.net closed) | `curl -sL is.gd/deckbnet \| bash` |
| Tuning + addons after WoW downloads | `curl -sL is.gd/deckwow \| bash -s -- --addons-only` |

Scripts:
- [`steam-deck-wow/setup.sh`](../steam-deck-wow/setup.sh) (`is.gd/deckwow`): the full setup. Re-running is always safe: finished steps are skipped, saved choices (`~/.local/state/steam-deck-wow/state.env`) are reused, so after any stop or crash the fix is usually just to run it again.
- [`bnet-folder.sh`](./bnet-folder.sh) (`is.gd/deckbnet`, in this folder): runs setup.sh `--bnet-folder`. Edits Battle.net's own settings file (`pfx/drive_c/users/steamuser/AppData/Roaming/Battle.net/Battle.net.config`, JSON) so its default install folder is the chosen drive, e.g. `D:/Games/` (the drive letter comes from Proton's `pfx/dosdevices`; `Z:` + full path if the card has no letter). Finds the existing `*Default*InstallPath*` key rather than assuming its name; if none exists it adds `Client.Install.DefaultInstallPath` and says so. Battle.net must be closed (it rewrites the file on exit); the file is backed up to `~/.local/state/steam-deck-wow/backups/bnet-*`. setup.sh v3 also does this automatically at the end of step 6 when WoW is going to a microSD card. Use it when Battle.net's folder picker won't accept the card (pressing Open does nothing).
- [`space-check.sh`](./space-check.sh) (`is.gd/deckspace`, in this folder): standalone, read-only. Shows free space on the internal drive (C: in Battle.net) and each microSD card against what the chosen WoW versions need, and the exact `Z:\run\media\…\Games` folder to pick in Battle.net. Exit code 0 = fits internally, 1 = fits only on microSD, 2 = no room.

Before downloading anything, setup.sh asks where WoW should go, listing each drive with its free space and whether it fits (needs: Forever/Retail ~128 GB per Blizzard, Classic ~60, Era/Anniversary ~25, estimates). It stops if the chosen drive is too small unless the user says continue. The choice is saved as `INSTALL_TO` and used to find WoW for addons later.

(`is.gd/deckwow` redirects to `https://raw.githubusercontent.com/its-everdred/skills/steam-deck-wow/steam-deck-wow/setup.sh`.)

## 1. First: has setup started, and how far did it get?

Always do this before diagnosing. Steps: 1 preflight · 2 choices · 3 Proton · 4 Battle.net installer · 5 Steam shortcut · 6 Battle.net installed · 7 WoW downloaded + Deck tuning · 8 addons.

**Get the progress report**, in this order of preference:
1. Shell access to the Deck (SSH, e.g. `ssh deck@steamdeck`, or a local session): run
   `curl -sL is.gd/deckwow | bash -s -- --status` and read its output. It changes nothing; it also writes a plain-text copy to `~/.local/state/steam-deck-wow/status.txt` (`STATUS step=N state=ok|todo|skip …` lines plus `LASTRUN`).
2. Otherwise ask the user to type the `--status` command above on the Deck and send a photo/screenshot or the text of what it prints.
3. If they can't run anything, ask what they last saw on screen and which step number it showed.

**Read it:**
- Every step `✗` and "setup has never run" → setup hasn't started. Give them `curl -sL is.gd/deckwow | bash`, and say it takes ~10 min to reach the Battle.net sign-in.
- The first `✗` is where it stopped. Report it as "Steps 1–N done ✓, stopped at step M: <label>".
- Steps 7–8 `✗` with "WoW not downloaded yet" and 1–6 `✓` → nothing is wrong: the game is still downloading in Battle.net. Tell them to run `--addons-only` once it finishes.
- "What went wrong" lists the `ERR` lines (and any `interrupted at step N`) from the **last** run. Map them with the table in section 2.
- All `✓` → done; any remaining issue is in section 3.

**Then reply** using the format in section 4: progress line, what went wrong, the fix, the resume command.

**Need more detail?** The full log is `~/.local/state/steam-deck-wow/setup.log`. Over SSH: `tail -n 200 ~/.local/state/steam-deck-wow/setup.log; cat ~/.local/state/steam-deck-wow/state.env`. Each run starts with `===== steam-deck-wow <version> · <date> · args: …`; only the last block matters. Prefixes: `=== Step N/8` step start, `OK`/`ERR`/`WRN` status, `RUN` command under a spinner, `ASK q -> a` a question and answer, `MANUAL`/`TODO` steps already shown to the user, `DRY` dry run. `state.env` holds saved choices: FLAVORS, ADDONS, COMPAT, COMPAT_NAME, APPID, STEAM_USER, WOW_DIR, LAUNCH_OPTS, INSTALL_TO (`internal` or a microSD mount point).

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

**Not enough space** (Battle.net shows little free on C:, or `Only N GB free`): C: is the Deck's internal drive (the Proton prefix lives in `~/.local/share/Steam`). Forever and Retail want ~128 GB free (Blizzard's figure); Classic ~60 GB, Era/Anniversary ~25 GB (estimates). Have the user run `curl -sL is.gd/deckspace | bash` ([space-check.sh](./space-check.sh)): it compares the internal drive and each microSD card with what their chosen flavors need, prints the exact `Z:\run\media\…\Games` folder to pick in Battle.net, and lists the biggest things on the internal drive (Steam > Settings > Storage moves games to the card). A 64 GB Deck needs the microSD route.

**Disk (microSD):** in Battle.net, change the install folder to `Z:\run\media\<card>\Games\` (`Z:` is the Deck's `/`). Then run `--addons-only --wow-dir '/run/media/<card>/Games/World of Warcraft'`.

**Performance (LCD Deck):** set a 40 FPS limit in the Quick Access menu (the script sets `maxFPS 40` and preset 4). Lower to preset 3 in towns and raids. Shader pre-caching should stay on. If the game stutters after a Proton change, the shader cache is rebuilding; it settles after a few minutes.

**Controller:** pick the shortcut's Gamepad template in Steam, or a Community layout searched by "ConsolePort". In game, Options > Gamepad > Enable. With ConsolePort, run its setup wizard (`/cp`). For a Steam Input conflict, check that "Steam Input" is on for the shortcut.

## 4. Reply format

1. Progress: "Steps 1–N done ✓ · stopped at step M: <label>" (or "setup hasn't started").
2. What went wrong: one line, the cause in plain words.
3. The numbered fix as paste-ready Konsole commands (use `~` paths, no sudo). Include the resume command with the right flag in the short form: `curl -sL is.gd/deckwow | bash -s -- <flags>`.
4. If the log doesn't match any row, ask for the full last block. If you have shell access, `python3 -I ~/.local/state/steam-deck-wow/sdw.py` holds the script's VDF/zip helpers: `shortcut-get <shortcuts.vdf> <appid> 'Battle.net (WoW)'` and `compat-get <config.vdf> <appid>` show the current Steam state.

Never delete a prefix, `compatdata` folder, WoW folder or `AddOns` folder. Rename or back up instead. Edit Steam's VDF files only while Steam is fully closed.
