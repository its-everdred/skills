#!/usr/bin/env bash
# wow-install/bnet-folder.sh: set Battle.net's default install folder to your microSD card
# (for when Battle.net's own folder picker won't let you choose it).
# Close Battle.net first. Backs up Battle.net's settings file before changing it.
#
# Run in Konsole:  curl -sL is.gd/deckbnet | bash
# Same as:         curl -sL is.gd/deckwow | bash -s -- --bnet-folder
# Part of the /wow-install skill: https://github.com/its-everdred/skills/tree/steam-deck-wow/wow-install
set -euo pipefail
url="https://raw.githubusercontent.com/its-everdred/skills/steam-deck-wow/steam-deck-wow/setup.sh"
exec bash <(curl -fsSL "$url") --bnet-folder "$@"
