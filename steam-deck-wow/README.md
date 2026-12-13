# steam-deck-wow

One script that sets up World of Warcraft on a Steam Deck (LCD or OLED, SteamOS 3.x) from Desktop Mode. It needs no root, no Claude and no git sign-in.

Supported versions: **WoW: Forever** (Blizzard's 2026 game, the default), Retail, Classic progression (Mists), Classic Era / Hardcore, and the Anniversary realms. All of them install through Battle.net running under Proton.

## Run it

On the Deck: **Power > Switch to Desktop**, open **Konsole**, paste:

```bash
curl -sL is.gd/deckwow | bash
```

`curl -fsSL … | bash` also works, because the script reads its prompts from the terminal.

Once WoW has finished downloading in Battle.net, run it again to install addons and apply the Deck tuning:

```bash
curl -sL is.gd/deckwow | bash -s -- --addons-only
```

Check how far setup got and what went wrong (changes nothing):

```bash
curl -sL is.gd/deckwow | bash -s -- --status
```

Room for WoW? Checks the Deck and each microSD card against what WoW needs (Forever/Retail want ~128 GB). The script is [`wow-install/space-check.sh`](../wow-install/space-check.sh). Setup also asks where to install before downloading anything, showing free space for each drive:

```bash
curl -sL is.gd/deckspace | bash
```

Battle.net's folder picker won't let you choose the microSD card? Close Battle.net and run this. It sets Battle.net's default install folder to the card (e.g. `D:\Games`), backing up its settings first. Setup does this automatically after installing Battle.net if you chose the card:

```bash
curl -sL is.gd/deckbnet | bash
```

Stuck? On any machine with Claude Code, run `/wow-install` ([skill](../wow-install/SKILL.md)). It checks progress first, then fixes what went wrong.

## What it does

| Step | Automated | Notes |
|------|-----------|-------|
| 1. Preflight | SteamOS, not root, Desktop Mode, curl/python3, network, Steam account, free space | Also fetches [gum](https://github.com/charmbracelet/gum) 0.17.0 into `~/.local/bin` for menus. If that fails it uses plain prompts. |
| 2. Choices | Checklists for WoW versions, addons, and Proton (GE-Proton or Proton Experimental) | Saved and reused on re-runs. `--rechoose` asks again. |
| 3. Proton | Latest GE-Proton into `~/.local/share/Steam/compatibilitytools.d`, sha512-verified | Skipped if already installed. |
| 4. Battle.net installer | `Battle.net-Setup.exe` into `~/.local/share/steam-deck-wow/` | |
| 5. Steam shortcut | Adds the non-Steam shortcut "Battle.net (WoW)" to `shortcuts.vdf` and sets its compat tool in `config.vdf` | Steam must be closed for this; the script asks first. Both files are backed up before any edit. |
| 6. Install Battle.net | Starts the installer through Steam, waits for `Battle.net Launcher.exe`, then points the shortcut at it | You click through the installer. |
| 7. Deck tuning | `WTF/Config.wtf`: gamepad on, 40 FPS (10 in the background), windowed fullscreen, graphics preset 4 (Retail 3) | Applied once per flavor. Settings you change in game are kept afterwards. `--retune` applies it again. |
| 8. Addons | Latest GitHub release of each chosen addon, using the build that matches each flavor (read from the release's `release.json`) | Existing folders it didn't install are backed up, and it asks before replacing them. Unchanged versions are skipped. |

What you still do by hand:

1. Sign into Battle.net and install your WoW version.
2. Pick a controller layout. In the shortcut's controller settings choose the **Gamepad** template, or browse Community layouts for "ConsolePort". In game, go to Options > Gamepad and enable it. (The tuning step already sets `GamePadEnable`.)
3. In the Quick Access menu (…) > Performance, set the framerate limit to 40. Keep shader pre-caching on.

## Addons

These install automatically from GitHub releases. If an addon has no build for a flavor, it is skipped for that flavor.

| Addon | Source | Forever | Retail | Classic flavors |
|-------|--------|:-:|:-:|:-:|
| ConsolePort (controller UI) | [seblindfors/ConsolePort](https://github.com/seblindfors/ConsolePort) | ✓ | ✓ | ✓ |
| Questie + QuestieDB | [Questie/Questie](https://github.com/Questie/Questie) | ✓ | – | ✓ |
| Deadly Boss Mods | [DeadlyBossMods/DeadlyBossMods](https://github.com/DeadlyBossMods/DeadlyBossMods) | ✓ | ✓ | ✓ |
| Advanced Interface Options | [Stanzilla/AdvancedInterfaceOptions](https://github.com/Stanzilla/AdvancedInterfaceOptions) | ✓ | ✓ | ✓ |
| BigWigs / LittleWigs | [BigWigsMods](https://github.com/BigWigsMods) | ✓ | ✓ | ✓ |
| Plater | [Tercioo/Plater-Nameplates](https://github.com/Tercioo/Plater-Nameplates) | ✓ | ✓ | ✓ |
| Bartender4 | [Nevcairiel/Bartender4](https://github.com/Nevcairiel/Bartender4) | ✓ | ✓ | ✓ |
| WeakAuras | [WeakAuras/WeakAuras2](https://github.com/WeakAuras/WeakAuras2) | – | – | ✓ |
| OmniCC | [tullamods/OmniCC](https://github.com/tullamods/OmniCC) | – | ✓ | ✓ |

The table reflects the releases as of December 2026. The script reads the current ones each run.

These have no GitHub release a script can fetch, so install them with [WowUp-CF](https://wowup.io) or by hand: Details! Damage Meter, Auctionator, Leatrix Plus, Bagnon (all on CurseForge).

## Options

```
--dry-run              print what would happen; change nothing
--addons-only          steps 7-8 only (after WoW finishes downloading; also updates addons)
--from-step N          resume at step N; earlier choices are reused
--flavor LIST          forever,retail,classic,era,anniversary
--wow-dir PATH         your "World of Warcraft" folder if it's somewhere unusual (e.g. microSD)
--launch-options STR   Steam launch options for the shortcut
--rechoose / --retune  ask the questions again / re-apply Config.wtf tuning
--yes / --no-gum       accept defaults / plain prompts
```

## Files

- Log: `~/.local/state/steam-deck-wow/setup.log`
- Saved choices: `~/.local/state/steam-deck-wow/state.env`
- Backups (shortcuts.vdf, config.vdf, Config.wtf, replaced addon folders): `~/.local/state/steam-deck-wow/backups/`

## When something breaks

Each failure prints the log path and the step to resume from. On any machine with Claude Code, run `/wow-install` and paste the log. That skill ([`../wow-install`](../wow-install)) maps each failure to its manual fix and tells you which flag to resume with.

Common fixes:

- **Battle.net bounces back to Steam, or its window is blank or black.** Switch Proton: `--rechoose --from-step 2`. Or add a launch option: `--from-step 5 --launch-options '%command% --in-process-gpu'`.
- **Not enough space.** Install the game to the microSD card. In Battle.net, choose a `Z:\run\media\…` folder, then run with `--addons-only --wow-dir '/run/media/…/World of Warcraft'`.
