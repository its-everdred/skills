#!/usr/bin/env bash
# wow-install/space-check.sh: is there room for World of Warcraft on this Steam Deck?
# Read-only. Checks the internal drive (C: in Battle.net) and every microSD card
# against what your WoW versions need, and tells you which folder to pick in Battle.net.
#
# Run in Konsole:  curl -sL is.gd/deckspace | bash
# Other versions:  curl -sL is.gd/deckspace | bash -s -- retail,classic
#                  (forever, retail, classic, era, anniversary; default: your saved
#                   choices from setup.sh, else forever)
# Part of the /wow-install skill: https://github.com/its-everdred/skills/tree/steam-deck-wow/wow-install

set -uo pipefail
if [ -t 1 ]; then
  C_R=$'\033[31m'; C_G=$'\033[32m'; C_Y=$'\033[33m'; C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'; C_0=$'\033[0m'
else C_R=""; C_G=""; C_Y=""; C_DIM=""; C_BOLD=""; C_0=""; fi
I_OK="✓"; I_BAD="✗"
S_FLAVORS="${1:-}"
STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/steam-deck-wow/state.env"
if [ -z "$S_FLAVORS" ] && [ -f "$STATE_FILE" ]; then S_FLAVORS=$(sed -n 's/^FLAVORS=//p' "$STATE_FILE"); fi

space_need() {
  if [ -n "${SDW_NEED_GB:-}" ]; then echo "$SDW_NEED_GB"; return 0; fi  # testing hook
  case "$1" in forever|retail) echo 128 ;; classic) echo 60 ;; era|anniversary) echo 25 ;; *) echo 128 ;; esac
}
STEAM_ROOT=""
find_steam_root() {
  local d
  for d in "${SDW_STEAM_ROOT:-}" "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.steam/root"; do
    [ -n "$d" ] && [ -d "$d/userdata" ] && { STEAM_ROOT=$(cd "$d" && pwd -P); return 0; }
  done
  return 1
}
free_gb_of() { df -Pk "$1" 2>/dev/null | awk 'NR==2{printf "%d", $4/1024/1024}'; }
sd_mounts() { # mount points of removable media (microSD), one per line
  if [ -n "${SDW_SD_MOUNTS:-}" ]; then printf '%s\n' "$SDW_SD_MOUNTS"; return 0; fi  # testing hook
  if command -v findmnt >/dev/null 2>&1; then
    findmnt -rn -o TARGET 2>/dev/null | grep -E '^/run/media/' | sed 's/\\x20/ /g'
  else
    for d in /run/media/*/ /run/media/*/*/; do [ -d "$d" ] && mountpoint -q "$d" 2>/dev/null && printf '%s\n' "${d%/}"; done
  fi
}
space_report() {
  local need=0 n fl label home_free best="" best_free=0 m mf verdict=2
  for fl in ${S_FLAVORS//,/ }; do n=$(space_need "$fl"); need=$((need + n)); label="${label:+$label + }$fl (~${n} GB)"; done
  if [ "$need" = 0 ]; then need=$(space_need forever); label="forever (~${need} GB, default)"; fi
  home_free=$(free_gb_of "$HOME")
  printf '\n%s💾 Room for WoW?%s  Planning for: %s\n\n' "$C_BOLD" "$C_0" "$label"
  if [ "${home_free:-0}" -ge "$need" ]; then
    printf '  %s%s%s Internal drive (C: in Battle.net)   %s%s GB free%s, enough\n' "$C_G" "$I_OK" "$C_0" "$C_BOLD" "$home_free" "$C_0"
  else
    printf '  %s%s%s Internal drive (C: in Battle.net)   %s%s GB free%s, need ~%s GB\n' "$C_R" "$I_BAD" "$C_0" "$C_BOLD" "${home_free:-?}" "$C_0" "$need"
  fi
  while IFS= read -r m; do
    [ -n "$m" ] || continue
    mf=$(free_gb_of "$m")
    if [ "${mf:-0}" -ge "$need" ]; then
      printf '  %s%s%s microSD %-26s %s%s GB free%s, enough\n' "$C_G" "$I_OK" "$C_0" "$m" "$C_BOLD" "$mf" "$C_0"
    else
      printf '  %s%s%s microSD %-26s %s%s GB free%s, need ~%s GB\n' "$C_R" "$I_BAD" "$C_0" "$m" "$C_BOLD" "${mf:-?}" "$C_0" "$need"
    fi
    if [ "${mf:-0}" -gt "$best_free" ]; then best=$m; best_free=$mf; fi
  done < <(sd_mounts)
  [ -z "$best" ] && printf '  %s-%s No microSD card found (insert one, or check it shows up in Dolphin).\n' "$C_DIM" "$C_0"
  printf '\n'
  if [ "${home_free:-0}" -ge "$need" ]; then
    verdict=0; printf '  ✅ %sInstall to the default C: folder.%s\n' "$C_G" "$C_0"
  elif [ -n "$best" ] && [ "$best_free" -ge "$need" ]; then
    local win; win="Z:$(printf '%s' "$best/Games" | tr '/' '\\')"
    verdict=1; printf '  👉 %sInstall WoW to the microSD card.%s In the Battle.net install screen:\n' "$C_Y" "$C_0"
    printf '     1. Click %sChange%s next to the install location\n' "$C_BOLD" "$C_0"
    printf '     2. Pick drive %sZ:%s and go to: %s%s%s  (Z: is the whole Deck; make the Games folder if needed)\n' "$C_BOLD" "$C_0" "$C_BOLD" "$win" "$C_0"
    printf '     3. Later, for addons: curl -sL is.gd/deckwow | bash -s -- --addons-only --wow-dir "%s/Games/World of Warcraft"\n' "$best"
  else
    verdict=2; printf '  ⛔ %sNot enough room anywhere yet.%s Free up space or use a bigger microSD card (256 GB+, A2 speed class recommended).\n' "$C_R" "$C_0"
  fi
  [ -n "$STEAM_ROOT" ] || find_steam_root || true
  if [ "${home_free:-0}" -lt "$need" ] && [ -n "$STEAM_ROOT" ]; then
    printf '\n  %sBiggest things on the internal drive:%s\n' "$C_DIM" "$C_0"
    du -sh "$STEAM_ROOT"/steamapps/common/*/ "$STEAM_ROOT"/steamapps/shadercache "$STEAM_ROOT"/steamapps/compatdata "$HOME/Downloads" 2>/dev/null \
      | sort -rh | head -n 6 | sed "s|$HOME|~|; s|^|     |"
    printf '  %sSteam games can be moved to the microSD card: Steam > Settings > Storage.%s\n' "$C_DIM" "$C_0"
  fi
  SPACE_VERDICT=$verdict
  printf '\n  %sBlizzard lists 128 GB free SSD space for Forever and Retail; Classic sizes are estimates. Battle.net shows the exact size.%s\n\n' "$C_DIM" "$C_0"
}

space_report; exit "$SPACE_VERDICT"
