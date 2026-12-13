#!/usr/bin/env bash
# steam-deck-wow/setup.sh
#
# Sets up World of Warcraft (WoW: Forever, Retail and the Classic flavors) on a
# Steam Deck running SteamOS 3.x, from Desktop Mode, without root:
#   GE-Proton -> Battle.net installer -> Steam shortcut with the compat tool ->
#   Battle.net install -> Deck tuning (Config.wtf) -> addons from GitHub releases.
#
# Run (in Konsole, Desktop Mode):
#   curl -sL is.gd/deckwow | bash
# (same as: bash <(curl -fsSL https://raw.githubusercontent.com/its-everdred/skills/steam-deck-wow/steam-deck-wow/setup.sh))
#
# Safe to re-run. Never uses sudo. Backs up anything it changes.
# Log: ~/.local/state/steam-deck-wow/setup.log
# Stuck? On any machine with Claude Code: /wow-install (checks progress + what went wrong).
# Progress check, changes nothing: curl -sL is.gd/deckwow | bash -s -- --status
# Room for WoW? (Deck + microSD):  curl -sL is.gd/deckspace | bash   (wow-install/space-check.sh)
# Re-running is safe: finished steps are skipped and saved choices are reused.

set -uo pipefail

SDW_VERSION="3.0.0"
TOTAL_STEPS=8
SHORTCUT_NAME="Battle.net (WoW)"
GUM_VERSION="0.17.0"
BNET_URL="https://downloader.battle.net/download/getInstallerForGame?os=win&gameProgram=BATTLENET_APP&version=Live"
GE_REPO="GloriousEggroll/proton-ge-custom"
FIX_SKILL="/wow-install"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/steam-deck-wow"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/steam-deck-wow"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/steam-deck-wow"
BIN_DIR="$HOME/.local/bin"
LOG="$STATE_DIR/setup.log"
STATE_FILE="$STATE_DIR/state.env"
PY="$STATE_DIR/sdw.py"
BNET_SETUP="$DATA_DIR/Battle.net-Setup.exe"

# --- flags -------------------------------------------------------------------
STATUS=0; SPACE=0; BNET_FOLDER=0; DRY=0; ASSUME_YES=0; NO_GUM=0; FROM_STEP=1; ONLY_ADDONS=0
OPT_FLAVORS=""; OPT_WOW_DIR=""; OPT_LAUNCH_OPTS=""; OPT_LAUNCH_SET=0; RECHOOSE=0; RETUNE=0

usage() {
  cat <<EOF
steam-deck-wow setup $SDW_VERSION

Usage: setup.sh [options]

  --bnet-folder          Set Battle.net's default install folder to your chosen drive (e.g. D:\Games)
                         by editing its settings file (Battle.net must be closed). Backs it up first.
  --space                Check free space (Deck + microSD) against what WoW needs; change nothing.
  --status               Show how far setup got and what went wrong last run; change nothing.
  --dry-run              Print what would happen; change nothing.
  --addons-only          Only tuning + addons (steps 7-8). Run after WoW finishes downloading.
  --from-step N          Resume at step N (1-$TOTAL_STEPS). Earlier choices are reused.
  --flavor LIST          Comma list: forever,retail,classic,era,anniversary
  --wow-dir PATH         Your "World of Warcraft" folder, if it is somewhere unusual.
  --launch-options STR   Steam launch options for the shortcut (e.g. '%command% --in-process-gpu').
  --rechoose             Ask the flavor/addon/Proton questions again.
  --retune               Apply the Deck Config.wtf tuning again (normally only once per flavor).
  --yes                  Accept defaults, no questions (still never deletes anything).
  --no-gum               Plain prompts instead of the gum menus.
  -h, --help             This help.

Steps: 1 preflight · 2 choices · 3 Proton · 4 Battle.net installer · 5 Steam shortcut
       6 install Battle.net · 7 Deck tuning · 8 addons
Log:   $LOG
Progress: --status (read-only). Stuck? On any machine with Claude Code: $FIX_SKILL
EOF
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --status) STATUS=1 ;;
      --space) SPACE=1 ;;
      --bnet-folder) BNET_FOLDER=1 ;;
      --dry-run) DRY=1 ;;
      --addons-only) ONLY_ADDONS=1; FROM_STEP=7 ;;
      --from-step) shift; FROM_STEP="${1:-}" ;;
      --from-step=*) FROM_STEP="${1#*=}" ;;
      --flavor|--flavors) shift; OPT_FLAVORS="${1:-}" ;;
      --flavor=*|--flavors=*) OPT_FLAVORS="${1#*=}" ;;
      --wow-dir) shift; OPT_WOW_DIR="${1:-}" ;;
      --wow-dir=*) OPT_WOW_DIR="${1#*=}" ;;
      --launch-options) shift; OPT_LAUNCH_OPTS="${1:-}"; OPT_LAUNCH_SET=1 ;;
      --launch-options=*) OPT_LAUNCH_OPTS="${1#*=}"; OPT_LAUNCH_SET=1 ;;
      --rechoose) RECHOOSE=1 ;;
      --retune) RETUNE=1 ;;
      --yes|-y) ASSUME_YES=1 ;;
      --no-gum) NO_GUM=1 ;;
      -h|--help) usage; exit 0 ;;
      *) echo "Unknown option: $1 (try --help)" >&2; exit 2 ;;
    esac
    shift
  done
  case "$FROM_STEP" in
    [1-8]) ;;
    *) echo "--from-step needs a number from 1 to $TOTAL_STEPS" >&2; exit 2 ;;
  esac
}

# --- output ------------------------------------------------------------------
if [ -t 1 ]; then
  C_R=$'\033[31m'; C_G=$'\033[32m'; C_Y=$'\033[33m'; C_B=$'\033[34m'; C_M=$'\033[35m'
  C_C=$'\033[36m'; C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'; C_0=$'\033[0m'
else
  C_R=""; C_G=""; C_Y=""; C_B=""; C_M=""; C_C=""; C_DIM=""; C_BOLD=""; C_0=""
fi
case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
  *UTF-8*|*utf8*|*UTF8*|*utf-8*) UTF=1 ;;
  *) UTF=0 ;;
esac
if [ "$UTF" = 1 ]; then I_OK="✓"; I_BAD="✗"; I_WARN="!"; I_ARROW="›"; else I_OK="ok"; I_BAD="x"; I_WARN="!"; I_ARROW=">"; fi

CURRENT_STEP=0
declare -a SUMMARY_DONE=() SUMMARY_TODO=() SUMMARY_FAIL=()

logf() { [ -d "$STATE_DIR" ] && printf '%s %s\n' "$(date '+%F %T')" "$*" >>"$LOG"; return 0; }
say()  { printf '%s\n' "$*"; logf "    $*"; }
ok()   { printf '  %s%s%s %s\n' "$C_G" "$I_OK" "$C_0" "$*"; logf "OK  $*"; }
bad()  { printf '  %s%s%s %s\n' "$C_R" "$I_BAD" "$C_0" "$*"; logf "ERR $*"; }
warn() { printf '  %s%s%s %s\n' "$C_Y" "$I_WARN" "$C_0" "$*"; logf "WRN $*"; }
info() { printf '  %s%s%s %s\n' "$C_DIM" "$I_ARROW" "$C_0" "$*"; logf "    $*"; }
dryp() { printf '  %s[dry-run]%s %s\n' "$C_M" "$C_0" "$*"; logf "DRY $*"; }
manual() {
  # manual "title" "line" "line"...: a boxed list of steps for the user.
  local title=$1; shift
  printf '  %s%s Do this by hand:%s %s\n' "$C_Y" "$I_WARN" "$C_0" "$title"
  logf "MANUAL $title"
  local n=1 line
  for line in "$@"; do printf '     %s%d.%s %s\n' "$C_BOLD" "$n" "$C_0" "$line"; logf "   $n. $line"; n=$((n+1)); done
}
stuck_hint() {
  printf '  %sStuck?%s Log: %s%s%s\n' "$C_Y" "$C_0" "$C_BOLD" "$LOG" "$C_0"
  printf '         On any machine with Claude Code: %s%s%s (it checks progress + reads the log).\n' "$C_BOLD" "$FIX_SKILL" "$C_0"
  printf '         Resume here later with: %s--from-step %s%s\n' "$C_BOLD" "$CURRENT_STEP" "$C_0"
}
step_fail() {
  # step_fail "what failed": records it, prints the hint, and lets the run continue.
  bad "$1"
  SUMMARY_FAIL+=("Step $CURRENT_STEP: $1")
  stuck_hint
}
step() {
  CURRENT_STEP=$1
  printf '\n%s%sStep %d/%d%s %s%s%s\n' "$C_BOLD" "$C_C" "$1" "$TOTAL_STEPS" "$C_0" "$C_BOLD" "$2" "$C_0"
  logf "=== Step $1/$TOTAL_STEPS: $2"
}
is_dry() { [ "$DRY" = 1 ]; }

banner() {
  printf '%s' "$C_B$C_BOLD"
  cat <<'EOF'

   __        __    __        __    ___           ___         _
   \ \      / /__  \ \      / /   / _ \ _ __    |   \ ___ __| |__
    \ \ /\ / / _ \  \ \ /\ / /   | (_) | '  \   | |) / -_) _| / /
     \ V  V / (_) |  \ V  V /     \___/|_|_|_|  |___/\___\__|_\_\
      \_/\_/ \___/    \_/\_/
EOF
  printf '%s' "$C_0"
  printf '   %sWorld of Warcraft on Steam Deck%s · setup %s\n' "$C_BOLD" "$C_0" "$SDW_VERSION"
  printf '   %sGE-Proton · Battle.net · Steam shortcut · Deck tuning · addons%s\n' "$C_DIM" "$C_0"
  is_dry && printf '   %sDRY RUN: nothing will be changed.%s\n' "$C_M" "$C_0"
  printf '   %sLog: %s%s\n' "$C_DIM" "$LOG" "$C_0"
}

# --- spinner ------------------------------------------------------------------
spin() {
  # spin "title" cmd args...: runs cmd (a function is fine) with a spinner; output goes to the log.
  local title=$1; shift
  if is_dry; then dryp "$title"; return 0; fi
  logf "RUN $title: $*"
  ("$@") >>"$LOG" 2>&1 &
  local pid=$! i=0 frames
  # shellcheck disable=SC1003
  if [ "$UTF" = 1 ]; then frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏); else frames=('|' '/' '-' '\'); fi
  if [ -t 1 ]; then
    while kill -0 "$pid" 2>/dev/null; do
      printf '\r  %s%s%s %s' "$C_C" "${frames[i % ${#frames[@]}]}" "$C_0" "$title"
      i=$((i+1)); sleep 0.1
    done
    printf '\r\033[K'
  fi
  wait "$pid"; local rc=$?
  if [ "$rc" -eq 0 ]; then ok "$title"; else bad "$title (exit $rc, details in log)"; fi
  return "$rc"
}

# --- prompts ------------------------------------------------------------------
HAVE_GUM=0
GUM=""
can_prompt() { [ "$ASSUME_YES" = 0 ] && [ -t 0 ]; }

ask_yn() {
  # ask_yn "question" y|n -> 0 for yes
  local q=$1 def=${2:-y} ans
  if ! can_prompt; then logf "ASK $q -> default $def"; [ "$def" = y ]; return; fi
  if [ "$HAVE_GUM" = 1 ]; then
    local d=(--default=true); [ "$def" = n ] && d=(--default=false)
    if "$GUM" confirm "${d[@]}" "$q"; then logf "ASK $q -> y"; return 0; else logf "ASK $q -> n"; return 1; fi
  fi
  local hint="[Y/n]"; [ "$def" = n ] && hint="[y/N]"
  read -r -p "  ? $q $hint " ans || ans=""
  ans=${ans:-$def}
  logf "ASK $q -> $ans"
  case "$ans" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

pause_enter() {
  can_prompt || return 0
  local _x; read -r -p "  $1 " _x || true
}

choose_multi() {
  # choose_multi "header" "key|label|on" ... -> prints chosen keys, one per line.
  local header=$1; shift
  local -a keys=() labels=() on=()
  local item
  for item in "$@"; do
    keys+=("${item%%|*}"); item=${item#*|}
    labels+=("${item%|*}"); on+=("${item##*|}")
  done
  local n=${#keys[@]} i
  if ! can_prompt; then
    for ((i=0; i<n; i++)); do [ "${on[i]}" = 1 ] && printf '%s\n' "${keys[i]}"; done
    return 0
  fi
  if [ "$HAVE_GUM" = 1 ]; then
    local sel="" out line
    for ((i=0; i<n; i++)); do [ "${on[i]}" = 1 ] && sel+="${sel:+,}${labels[i]}"; done
    if out=$("$GUM" choose --no-limit --header "$header  (x toggles, enter confirms)" \
          --selected="$sel" --height 16 "${labels[@]}" </dev/tty); then
      while IFS= read -r line; do
        for ((i=0; i<n; i++)); do [ "$line" = "${labels[i]}" ] && printf '%s\n' "${keys[i]}"; done
      done <<<"$out"
      return 0
    fi
    warn "Menu closed; falling back to plain prompts." >&2
  fi
  local ans tok
  while true; do
    printf '\n  %s%s%s\n' "$C_BOLD" "$header" "$C_0" >&2
    for ((i=0; i<n; i++)); do
      local box="[ ]"; [ "${on[i]}" = 1 ] && box="[${C_G}x${C_0}]"
      printf '   %2d) %s %s\n' "$((i+1))" "$box" "${labels[i]}" >&2
    done
    read -r -p "  Type numbers to toggle (e.g. 2 5), 'a' all, 'n' none, Enter to accept: " ans </dev/tty || ans=""
    [ -z "$ans" ] && break
    for tok in $ans; do
      case "$tok" in
        a) for ((i=0; i<n; i++)); do on[i]=1; done ;;
        n) for ((i=0; i<n; i++)); do on[i]=0; done ;;
        *[!0-9]*) ;;
        *) if [ "$tok" -ge 1 ] && [ "$tok" -le "$n" ]; then
             i=$((tok-1)); if [ "${on[i]}" = 1 ]; then on[i]=0; else on[i]=1; fi
           fi ;;
      esac
    done
  done
  for ((i=0; i<n; i++)); do [ "${on[i]}" = 1 ] && printf '%s\n' "${keys[i]}"; done
  return 0
}

choose_one() {
  # choose_one "header" "key|label" ... -> prints the chosen key (first is the default).
  local header=$1; shift
  local -a keys=() labels=()
  local item i
  for item in "$@"; do keys+=("${item%%|*}"); labels+=("${item#*|}"); done
  if ! can_prompt; then printf '%s\n' "${keys[0]}"; return 0; fi
  if [ "$HAVE_GUM" = 1 ]; then
    local out
    if out=$("$GUM" choose --header "$header" "${labels[@]}" </dev/tty); then
      for ((i=0; i<${#keys[@]}; i++)); do [ "$out" = "${labels[i]}" ] && { printf '%s\n' "${keys[i]}"; return 0; }; done
    fi
  fi
  printf '\n  %s%s%s\n' "$C_BOLD" "$header" "$C_0" >&2
  for ((i=0; i<${#keys[@]}; i++)); do printf '   %d) %s\n' "$((i+1))" "${labels[i]}" >&2; done
  local ans; read -r -p "  Choice [1]: " ans </dev/tty || ans=""
  ans=${ans:-1}
  case "$ans" in *[!0-9]*) ans=1 ;; esac
  { [ "$ans" -ge 1 ] && [ "$ans" -le "${#keys[@]}" ]; } || ans=1
  printf '%s\n' "${keys[ans-1]}"
}

# --- data ---------------------------------------------------------------------
# key|label|folder|release.json flavors (in order of preference)
FLAVORS=(
  "forever|WoW: Forever (new 2026 game, levels 1-60)|_forever_|forever"
  "retail|Retail (current expansion)|_retail_|mainline"
  "classic|Classic progression (Mists of Pandaria Classic)|_classic_|mists,cata,wrath"
  "era|Classic Era / Hardcore|_classic_era_|classic"
  "anniversary|Anniversary realms|_anniversary_|bcc,classic"
)
# Free space to plan for, in GB. Forever and Retail: Blizzard lists 128 GB free SSD space.
# The Classic numbers are estimates (Battle.net shows the exact size on its install screen).
space_need() {
  if [ -n "${SDW_NEED_GB:-}" ]; then echo "$SDW_NEED_GB"; return 0; fi  # testing hook
  case "$1" in forever|retail) echo 128 ;; classic) echo 60 ;; era|anniversary) echo 25 ;; *) echo 128 ;; esac
}
# key|name|github repo|what it does|default on
ADDONS=(
  "consoleport|ConsolePort|seblindfors/ConsolePort|controller UI, the big one for Deck|1"
  "questie|Questie (+QuestieDB)|Questie/Questie|quest helper; Classic flavors and Forever|1"
  "dbm|Deadly Boss Mods|DeadlyBossMods/DeadlyBossMods|boss timers and warnings|1"
  "aio|Advanced Interface Options|Stanzilla/AdvancedInterfaceOptions|hidden settings (handy on a small screen)|1"
  "bigwigs|BigWigs|BigWigsMods/BigWigs|boss mods, DBM alternative (pick one)|0"
  "littlewigs|LittleWigs|BigWigsMods/LittleWigs|dungeon modules for BigWigs|0"
  "plater|Plater|Tercioo/Plater-Nameplates|readable nameplates|0"
  "bartender4|Bartender4|Nevcairiel/Bartender4|action bars (skip if you use ConsolePort bars)|0"
  "weakauras|WeakAuras|WeakAuras/WeakAuras2|custom alerts; Classic flavors only|0"
  "omnicc|OmniCC|tullamods/OmniCC|cooldown numbers on buttons|0"
)
# Popular addons with no GitHub release a script can fetch: install with WowUp-CF or by hand.
MANUAL_ADDONS=(
  "Details! Damage Meter|https://www.curseforge.com/wow/addons/details"
  "Auctionator|https://www.curseforge.com/wow/addons/auctionator"
  "Leatrix Plus|https://www.curseforge.com/wow/addons/leatrix-plus"
  "Bagnon|https://www.curseforge.com/wow/addons/bagnon"
)

flavor_field() { # flavor_field key fieldno
  local f
  for f in "${FLAVORS[@]}"; do
    [ "${f%%|*}" = "$1" ] && { printf '%s\n' "$f" | cut -d'|' -f"$2"; return 0; }
  done
  return 1
}
addon_field() {
  local a
  for a in "${ADDONS[@]}"; do
    [ "${a%%|*}" = "$1" ] && { printf '%s\n' "$a" | cut -d'|' -f"$2"; return 0; }
  done
  return 1
}

# --- state ----------------------------------------------------------------------
S_FLAVORS=""; S_ADDONS=""; S_COMPAT=""; S_COMPAT_NAME=""; S_APPID=""; S_STEAM_USER=""; S_WOW_DIR=""
S_LAUNCH_OPTS=""; S_INSTALL_TO=""
load_state() {
  [ -f "$STATE_FILE" ] || return 0
  local k v
  while IFS='=' read -r k v; do
    case "$k" in
      FLAVORS) S_FLAVORS=$v ;; ADDONS) S_ADDONS=$v ;; COMPAT) S_COMPAT=$v ;;
      COMPAT_NAME) S_COMPAT_NAME=$v ;; APPID) S_APPID=$v ;; STEAM_USER) S_STEAM_USER=$v ;;
      WOW_DIR) S_WOW_DIR=$v ;; LAUNCH_OPTS) S_LAUNCH_OPTS=$v ;; INSTALL_TO) S_INSTALL_TO=$v ;;
    esac
  done <"$STATE_FILE"
}
save_state() {
  is_dry && return 0
  {
    printf 'FLAVORS=%s\nADDONS=%s\nCOMPAT=%s\nCOMPAT_NAME=%s\n' "$S_FLAVORS" "$S_ADDONS" "$S_COMPAT" "$S_COMPAT_NAME"
    printf 'APPID=%s\nSTEAM_USER=%s\nWOW_DIR=%s\nLAUNCH_OPTS=%s\nINSTALL_TO=%s\n' "$S_APPID" "$S_STEAM_USER" "$S_WOW_DIR" "$S_LAUNCH_OPTS" "$S_INSTALL_TO"
  } >"$STATE_FILE.tmp" && mv "$STATE_FILE.tmp" "$STATE_FILE"
}

# --- python helper (VDF, zip, json) --------------------------------------------
write_py() {
  cat >"$PY" <<'PYEOF'
import json, os, re, struct, sys, zipfile, zlib

# ---- binary VDF (shortcuts.vdf) ----
def _cstr(b, i):
    j = b.index(b"\x00", i)
    return b[i:j].decode("utf-8", "surrogateescape"), j + 1

def bvdf_read(b, i=0):
    d = {}
    while True:
        t = b[i]; i += 1
        if t == 0x08:
            return d, i
        k, i = _cstr(b, i)
        if t == 0x00:
            v, i = bvdf_read(b, i)
        elif t == 0x01:
            s, i = _cstr(b, i); v = ("s", s)
        elif t == 0x02:
            v = ("i", struct.unpack_from("<i", b, i)[0]); i += 4
        elif t == 0x03:
            v = ("f", struct.unpack_from("<f", b, i)[0]); i += 4
        elif t == 0x07:
            v = ("q", struct.unpack_from("<Q", b, i)[0]); i += 8
        elif t == 0x0A:
            v = ("l", struct.unpack_from("<q", b, i)[0]); i += 8
        else:
            raise ValueError("unknown VDF type 0x%02x at %d" % (t, i - 1))
        d[k] = v

def _enc(s):
    return s.encode("utf-8", "surrogateescape") + b"\x00"

def bvdf_write(d):
    out = b""
    for k, v in d.items():
        if isinstance(v, dict):
            out += b"\x00" + _enc(k) + bvdf_write(v)
        else:
            t, x = v
            if t == "s": out += b"\x01" + _enc(k) + _enc(x)
            elif t == "i": out += b"\x02" + _enc(k) + struct.pack("<i", x)
            elif t == "f": out += b"\x03" + _enc(k) + struct.pack("<f", x)
            elif t == "q": out += b"\x07" + _enc(k) + struct.pack("<Q", x)
            elif t == "l": out += b"\x0A" + _enc(k) + struct.pack("<q", x)
    return out + b"\x08"

def load_shortcuts(path):
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        return {"shortcuts": {}}
    with open(path, "rb") as f:
        b = f.read()
    d, _ = bvdf_read(b, 0)
    if "shortcuts" not in d:
        d["shortcuts"] = {}
    return d

def signed(appid):
    appid = int(appid)
    return appid - (1 << 32) if appid >= (1 << 31) else appid

def find_shortcut(sc, appid, name):
    for k, e in sc.items():
        if not isinstance(e, dict): continue
        a = e.get("appid") or e.get("AppID")
        if a and a[0] == "i" and a[1] == signed(appid):
            return k
    for k, e in sc.items():
        if not isinstance(e, dict): continue
        n = e.get("AppName") or e.get("appname")
        if n and n[1] == name:
            return k
    return None

def cmd_appid(seed):
    print(zlib.crc32(seed.encode()) & 0xFFFFFFFF | 0x80000000)

def cmd_shortcut_get(path, appid, name):
    d = load_shortcuts(path)
    k = find_shortcut(d["shortcuts"], appid, name)
    if k is None:
        sys.exit(3)
    e = d["shortcuts"][k]
    exe = (e.get("Exe") or e.get("exe") or ("s", ""))[1]
    a = e.get("appid") or e.get("AppID") or ("i", 0)
    print("%s\t%s" % (a[1] & 0xFFFFFFFF, exe.strip('"')))

def cmd_shortcut_upsert(path, appid, name, exe, startdir, launch):
    d = load_shortcuts(path)
    sc = d["shortcuts"]
    k = find_shortcut(sc, appid, name)
    fields = [
        ("appid", ("i", signed(appid))), ("AppName", ("s", name)), ("Exe", ("s", '"%s"' % exe)),
        ("StartDir", ("s", '"%s"' % startdir)), ("icon", ("s", "")), ("ShortcutPath", ("s", "")),
        ("LaunchOptions", ("s", launch)), ("IsHidden", ("i", 0)), ("AllowDesktopConfig", ("i", 1)),
        ("AllowOverlay", ("i", 1)), ("OpenVR", ("i", 0)), ("Devkit", ("i", 0)), ("DevkitGameID", ("s", "")),
        ("DevkitOverrideAppID", ("i", 0)), ("LastPlayTime", ("i", 0)), ("FlatpakAppID", ("s", "")),
    ]
    if k is None:
        k = str(max([int(x) for x in sc if x.isdigit()] + [-1]) + 1)
        e = {}
        for fk, fv in fields: e[fk] = fv
        e["tags"] = {}
        sc[k] = e
        action = "added"
    else:
        e = sc[k]
        # Keep the existing appid so the Proton prefix (compatdata/<appid>) stays the same.
        for fk, fv in fields:
            if fk in ("appid", "LastPlayTime", "icon", "IsHidden"): continue
            for alt in list(e.keys()):
                if alt.lower() == fk.lower() and alt != fk:
                    del e[alt]
            e[fk] = fv
        action = "updated"
    tmp = path + ".sdw-tmp"
    with open(tmp, "wb") as f:
        f.write(bvdf_write(d))
    os.replace(tmp, path)
    print(action)

# ---- text VDF (config.vdf) ----
_tok = re.compile(r'\s*(?:"((?:[^"\\]|\\.)*)"|([{}])|//[^\n]*)', re.S)

def tvdf_parse(text):
    pos = 0; stack = [[]]; key = None
    while True:
        m = _tok.match(text, pos)
        if not m or m.end() == pos:
            break
        pos = m.end()
        s, brace = m.group(1), m.group(2)
        if s is None and brace is None:
            continue
        if brace == "{":
            new = []; stack[-1].append([key, new]); stack.append(new); key = None
        elif brace == "}":
            stack.pop()
        elif key is None:
            key = s
        else:
            stack[-1].append([key, s]); key = None
    if text[pos:].strip():
        raise ValueError("could not parse config.vdf near offset %d" % pos)
    return stack[0]

def tvdf_dump(items, ind=0):
    out = []
    for k, v in items:
        if isinstance(v, list):
            out.append("\t" * ind + '"%s"\n' % k + "\t" * ind + "{\n" + tvdf_dump(v, ind + 1) + "\t" * ind + "}\n")
        else:
            out.append("\t" * ind + '"%s"\t\t"%s"\n' % (k, v))
    return "".join(out)

def _child(items, name, create=True):
    for kv in items:
        if kv[0].lower() == name.lower() and isinstance(kv[1], list):
            return kv[1]
    if not create:
        return None
    new = []; items.append([name, new]); return new

def cmd_compat_set(path, appid, tool):
    with open(path, encoding="utf-8", errors="surrogateescape") as f:
        root = tvdf_parse(f.read())
    store = _child(root, "InstallConfigStore", create=False)
    if store is None:
        raise SystemExit("InstallConfigStore not found in config.vdf")
    steam = _child(_child(_child(store, "Software"), "Valve"), "Steam")
    m = _child(steam, "CompatToolMapping")
    entry = [["name", tool], ["config", ""], ["priority", "250"]]
    for kv in m:
        if kv[0] == str(appid):
            if kv[1] == entry:
                print("unchanged"); return
            kv[1] = entry; break
    else:
        m.append([str(appid), entry])
    tmp = path + ".sdw-tmp"
    with open(tmp, "w", encoding="utf-8", errors="surrogateescape") as f:
        f.write(tvdf_dump(root))
    os.replace(tmp, path)
    print("set")

def cmd_compat_get(path, appid):
    with open(path, encoding="utf-8", errors="surrogateescape") as f:
        root = tvdf_parse(f.read())
    store = _child(root, "InstallConfigStore", create=False) or []
    node = store
    for n in ("Software", "Valve", "Steam", "CompatToolMapping"):
        node = _child(node, n, create=False)
        if node is None: sys.exit(3)
    for kv in node:
        if kv[0] == str(appid) and isinstance(kv[1], list):
            for a, b in kv[1]:
                if a == "name": print(b); return
    sys.exit(3)

# ---- addons ----
def cmd_pick(release_json, flavors):
    with open(release_json) as f:
        rel = json.load(f)
    for fl in flavors.split(","):
        for r in rel.get("releases", []):
            if any(m.get("flavor") == fl for m in r.get("metadata", [])):
                print("%s\t%s\t%s" % (r["filename"], r.get("version", "?"), fl)); return
    sys.exit(3)

def cmd_unzip(zpath, dest):
    dest = os.path.realpath(dest)
    tops = set()
    with zipfile.ZipFile(zpath) as z:
        for n in z.namelist():
            target = os.path.realpath(os.path.join(dest, n))
            if not (target == dest or target.startswith(dest + os.sep)):
                raise SystemExit("unsafe path in zip: " + n)
            parts = n.split("/")
            if len(parts) > 1 and parts[0]:
                tops.add(parts[0])
        z.extractall(dest)
    for t in sorted(tops):
        print(t)

def cmd_wtf_set(path, *pairs):
    lines = []
    if os.path.exists(path):
        with open(path, encoding="utf-8", errors="surrogateescape") as f:
            lines = f.read().splitlines()
    for p in pairs:
        k, v = p.split("=", 1)
        rx = re.compile(r'^SET\s+%s\s' % re.escape(k), re.I)
        new = 'SET %s "%s"' % (k, v)
        for i, l in enumerate(lines):
            if rx.match(l):
                lines[i] = new; break
        else:
            lines.append(new)
    with open(path, "w", encoding="utf-8", errors="surrogateescape") as f:
        f.write("\n".join(lines) + "\n")

if __name__ == "__main__":
    c, a = sys.argv[1], sys.argv[2:]
    {"appid": cmd_appid, "shortcut-get": cmd_shortcut_get, "shortcut-upsert": cmd_shortcut_upsert,
     "compat-set": cmd_compat_set, "compat-get": cmd_compat_get, "pick": cmd_pick,
     "unzip": cmd_unzip, "wtf-set": cmd_wtf_set}[c](*a)
PYEOF
}
py() { python3 -I "$PY" "$@"; }

# --- steam helpers --------------------------------------------------------------
STEAM_ROOT=""
find_steam_root() {
  local d
  for d in "${SDW_STEAM_ROOT:-}" "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.steam/root"; do
    [ -n "$d" ] && [ -d "$d/userdata" ] && { STEAM_ROOT=$(cd "$d" && pwd -P); return 0; }
  done
  return 1
}
find_steam_user() {
  # The most recently used Steam account: newest localconfig.vdf.
  local best="" bt=0 d t id
  for d in "$STEAM_ROOT"/userdata/*/; do
    id=$(basename "$d")
    case "$id" in 0|anonymous|*[!0-9]*) continue ;; esac
    t=$(stat -c %Y "$d/config/localconfig.vdf" 2>/dev/null || stat -f %m "$d/config/localconfig.vdf" 2>/dev/null || echo 0)
    if [ -z "$best" ] || [ "$t" -gt "$bt" ]; then best=$id; bt=$t; fi
  done
  [ -n "$best" ] && printf '%s\n' "$best"
}
steam_running() { pgrep -x steam >/dev/null 2>&1 || pgrep -x steamwebhelper >/dev/null 2>&1; }
close_steam() {
  steam_running || return 0
  if is_dry; then dryp "close Steam (steam -shutdown)"; return 0; fi
  if ! ask_yn "Steam must be closed for this. Close Steam now? (it reopens afterwards)" y; then
    return 1
  fi
  steam -shutdown >/dev/null 2>&1 &
  local i
  for i in $(seq 1 90); do steam_running || { ok "Steam closed"; sleep 2; return 0; }; sleep 1; done
  warn "Steam is still running after 90s."
  return 1
}
start_steam() {
  steam_running && return 0
  if is_dry; then dryp "start Steam"; return 0; fi
  command -v steam >/dev/null 2>&1 || return 1
  (setsid steam >/dev/null 2>&1 &)
  local i
  for i in $(seq 1 120); do pgrep -x steamwebhelper >/dev/null 2>&1 && { sleep 8; ok "Steam started"; return 0; }; sleep 1; done
  return 1
}
latest_local_ge() {
  local d
  for d in "$STEAM_ROOT"/compatibilitytools.d/GE-Proton*/; do [ -f "$d/proton" ] && basename "$d"; done | sort -V | tail -n1
}
prefix_dir() { printf '%s/steamapps/compatdata/%s/pfx\n' "$STEAM_ROOT" "$S_APPID"; }
launcher_path() { printf '%s/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe\n' "$(prefix_dir)"; }
gameid() { printf '%u\n' "$(( (S_APPID << 32) | 0x02000000 ))"; }

backup_file() {
  # backup_file path [label] -> copies to $STATE_DIR/backups/[label-]<name>.<timestamp>
  [ -f "$1" ] || return 0
  is_dry && { dryp "back up $1"; return 0; }
  mkdir -p "$STATE_DIR/backups"
  local dest
  dest="$STATE_DIR/backups/${2:+$2-}$(basename "$1").$(date +%Y%m%d-%H%M%S)"
  cp -p "$1" "$dest" && logf "backup $1 -> $dest"
}

download() { # download url dest  (atomic)
  curl -fsSL --retry 3 --connect-timeout 20 -o "$2.part" "$1" && mv "$2.part" "$2"
}

# --- step 1: preflight ------------------------------------------------------------
step_preflight() {
  step 1 "Preflight checks 🔍"
  local os_id="" os_name=""
  if [ -r /etc/os-release ]; then
    # shellcheck source=/dev/null
    os_id=$(. /etc/os-release && printf '%s' "${ID:-}")
    # shellcheck source=/dev/null
    os_name=$(. /etc/os-release && printf '%s %s' "${NAME:-}" "${VERSION_ID:-}")
  fi
  if [ "$EUID" -eq 0 ]; then
    bad "Running as root. Run this as your normal user (deck), without sudo."
    exit 1
  fi
  if [ "${BASH_VERSINFO[0]}" -lt 4 ]; then
    bad "Needs bash 4 or newer (found $BASH_VERSION)."; exit 1
  fi
  case "$(uname -s)" in
    Linux)
      if [ "$os_id" = steamos ]; then ok "SteamOS detected ($os_name)"
      else
        warn "This is not SteamOS (${os_name:-unknown Linux}). It may still work with native Steam."
        ask_yn "Continue anyway?" n || exit 1
      fi ;;
    *)
      if is_dry || [ "${SDW_TEST:-0}" = 1 ]; then warn "Not Linux ($(uname -s)); continuing because of --dry-run/SDW_TEST."
      else bad "This script is for a Steam Deck (SteamOS). Use --dry-run to preview elsewhere."; exit 1; fi ;;
  esac
  if [ -n "${GAMESCOPE_WAYLAND_DISPLAY:-}" ] || { [ "$(uname -s)" = Linux ] && ! pgrep -x plasmashell >/dev/null 2>&1; }; then
    warn "Looks like Gaming Mode or no desktop session. Use Desktop Mode (Power > Switch to Desktop) for this."
  else
    ok "Desktop Mode"
  fi
  local t missing=""
  for t in curl python3 tar df; do command -v "$t" >/dev/null 2>&1 || missing+=" $t"; done
  if [ -n "$missing" ]; then
    bad "Missing tools:$missing"
    manual "Install the missing tools" "These ship with SteamOS; if they are gone, a SteamOS update or repair restores them."
    exit 1
  fi
  ok "Tools present (curl, python3, tar)"
  if curl -fsI --max-time 15 https://github.com >/dev/null 2>&1; then ok "Network: GitHub reachable"
  else
    bad "Can't reach github.com."
    manual "Fix the network" "Connect to Wi-Fi (Desktop Mode: network icon in the taskbar)." "Run this script again."
    exit 1
  fi
  if find_steam_root; then ok "Steam found at $STEAM_ROOT"
  else
    bad "No Steam data folder (~/.local/share/Steam/userdata)."
    manual "Start Steam once" "Open Steam and sign in." "Run this script again."
    exit 1
  fi
  if [ -z "$S_STEAM_USER" ] || [ ! -d "$STEAM_ROOT/userdata/$S_STEAM_USER" ]; then S_STEAM_USER=$(find_steam_user || true); fi
  if [ -n "$S_STEAM_USER" ]; then ok "Steam account folder: userdata/$S_STEAM_USER"
  else warn "No signed-in Steam account found yet; the shortcut step will need it."; fi
  local free_kb free_gb
  free_kb=$(df -Pk "$HOME" | awk 'NR==2{print $4}')
  free_gb=$((free_kb / 1024 / 1024))
  if [ "$free_gb" -lt 128 ]; then
    warn "${free_gb} GB free on the Deck's internal drive (Battle.net calls it C:). WoW: Forever and Retail want ~128 GB."
    info "The space check after step 2 will tell you whether to install WoW to the microSD card. Or run: --space"
  else
    ok "${free_gb} GB free"
  fi
  setup_gum
}

setup_gum() {
  [ "$NO_GUM" = 1 ] && return 0
  if command -v gum >/dev/null 2>&1; then GUM=$(command -v gum); HAVE_GUM=1; return 0; fi
  if [ -x "$BIN_DIR/gum" ]; then GUM="$BIN_DIR/gum"; HAVE_GUM=1; return 0; fi
  is_dry && { info "gum not installed (dry run: plain prompts)"; return 0; }
  local arch os
  case "$(uname -m)" in x86_64|amd64) arch=x86_64 ;; aarch64|arm64) arch=arm64 ;; *) return 0 ;; esac
  case "$(uname -s)" in Linux) os=Linux ;; Darwin) os=Darwin ;; *) return 0 ;; esac
  local name="gum_${GUM_VERSION}_${os}_${arch}"
  local url="https://github.com/charmbracelet/gum/releases/download/v${GUM_VERSION}/${name}.tar.gz"
  local tmp="$CACHE_DIR/gum"
  # shellcheck disable=SC2329  # called through spin
  fetch_gum() {
    rm -rf "$tmp" && mkdir -p "$tmp" "$BIN_DIR" &&
    download "$url" "$tmp/gum.tar.gz" && tar -xzf "$tmp/gum.tar.gz" -C "$tmp" &&
    install -m 755 "$(find "$tmp" -type f -name gum | head -n1)" "$BIN_DIR/gum"
  }
  if spin "Fetching gum $GUM_VERSION for nicer menus (optional)" fetch_gum && "$BIN_DIR/gum" --version >/dev/null 2>&1; then
    GUM="$BIN_DIR/gum"; HAVE_GUM=1
  else
    info "Using plain prompts instead (that's fine)."
  fi
}

# Runs before anything is downloaded: is there room, and where should WoW go?
space_gate() {
  step 2 "Where should WoW go? 💾"
  local need=0 fl n home_free m mf fits label first_fit="" choice win
  local -a opts=()
  for fl in ${S_FLAVORS//,/ }; do n=$(space_need "$fl"); need=$((need + n)); done
  [ "$need" = 0 ] && need=$(space_need forever)
  info "Your WoW choice (${S_FLAVORS:-forever}) needs about ${need} GB free."
  home_free=$(free_gb_of "$HOME"); home_free=${home_free:-0}
  if [ "$home_free" -ge "$need" ]; then fits="✅ fits"; first_fit=internal; else fits="❌ too small"; fi
  opts+=("internal|Internal drive (C: in Battle.net): ${home_free} GB free · ${fits}")
  while IFS= read -r m; do
    [ -n "$m" ] || continue
    mf=$(free_gb_of "$m"); mf=${mf:-0}
    if [ "$mf" -ge "$need" ]; then fits="✅ fits"; [ -z "$first_fit" ] && first_fit=$m; else fits="❌ too small"; fi
    opts+=("$m|microSD ${m##*/}: ${mf} GB free · ${fits}")
  done < <(sd_mounts)
  # Put the saved choice, else the first location that fits, at the top (it's the default).
  local top=${S_INSTALL_TO:-$first_fit} o
  local -a ordered=()
  if [ -n "$top" ]; then for o in "${opts[@]}"; do [ "${o%%|*}" = "$top" ] && ordered+=("$o"); done; fi
  for o in "${opts[@]}"; do [ "${o%%|*}" = "$top" ] || ordered+=("$o"); done
  [ "${#opts[@]}" -eq 1 ] && info "No microSD card found. Insert one now and re-run if you want to install there."
  choice=$(choose_one "Install WoW where? (needs ~${need} GB)" "${ordered[@]}")
  S_INSTALL_TO=$choice; save_state
  if [ "$choice" = internal ]; then mf=$home_free; label="the internal drive"; else mf=$(free_gb_of "$choice"); mf=${mf:-0}; label="microSD ${choice##*/}"; fi
  if [ "$mf" -lt "$need" ]; then
    bad "Only ${mf} GB free on ${label}; WoW needs ~${need} GB."
    if is_dry; then return 0; fi
    if ask_yn "Continue anyway? (Battle.net installs fine; the game download won't fit yet)" n; then
      SUMMARY_TODO+=("Free up space on ${label} before downloading WoW (check: curl -sL is.gd/deckspace | bash)")
    else
      info "Stopped before downloading anything. Free up space or add a bigger microSD card, then run again: curl -sL is.gd/deckwow | bash"
      [ "$home_free" -lt "$need" ] && [ -n "$STEAM_ROOT" ] && {
        info "Biggest things on the internal drive:"
        du -sh "$STEAM_ROOT"/steamapps/common/*/ "$STEAM_ROOT"/steamapps/shadercache 2>/dev/null | sort -rh | head -n 5 | sed "s|$HOME|~|; s|^|     |"
        info "Steam games can be moved to the microSD card: Steam > Settings > Storage."
      }
      trap - EXIT; exit 1
    fi
  else
    ok "WoW goes on ${label} (${mf} GB free)"
  fi
  if [ "$choice" != internal ]; then
    if ! is_dry; then mkdir -p "$choice/Games" 2>/dev/null || warn "Couldn't create $choice/Games (read-only card?)"; fi
    win="Z:$(printf '%s' "$choice/Games" | tr '/' '\\')"
    info "When Battle.net asks where to install WoW: Change > drive Z: > ${win}"
    SUMMARY_TODO+=("In Battle.net's WoW install screen: Change > ${win}")
  fi
}

# --- step 2: choices ------------------------------------------------------------------
step_choose() {
  step 2 "Choose your WoW, addons and Proton 🎮"
  if [ -n "$S_FLAVORS" ] && [ -n "$S_COMPAT" ] && [ "$RECHOOSE" = 0 ] && [ -z "$OPT_FLAVORS" ]; then
    info "Saved choices: flavors=$S_FLAVORS addons=${S_ADDONS:-none} proton=$S_COMPAT"
    if ask_yn "Keep these choices?" y; then ok "Using saved choices"; return 0; fi
  fi
  choose_flavors
  choose_addons
  local c
  c=$(choose_one "Which Proton runs Battle.net?" \
      "ge|GE-Proton, latest (recommended; downloaded now, ~500 MB)" \
      "proton_experimental|Proton Experimental (Steam downloads it on first launch)")
  S_COMPAT=$c
  ok "Proton: $S_COMPAT"
  save_state
}
choose_flavors() {
  if [ -n "$OPT_FLAVORS" ]; then
    local f
    for f in ${OPT_FLAVORS//,/ }; do flavor_field "$f" 1 >/dev/null || { bad "Unknown flavor '$f'"; exit 2; }; done
    S_FLAVORS=$OPT_FLAVORS
  else
    local -a items=() ; local f key on
    for f in "${FLAVORS[@]}"; do
      key=${f%%|*}; on=0
      if [ -n "$S_FLAVORS" ]; then case ",$S_FLAVORS," in *",$key,"*) on=1 ;; esac
      elif [ "$key" = forever ]; then on=1; fi
      items+=("$key|$(printf '%s' "$f" | cut -d'|' -f2)|$on")
    done
    S_FLAVORS=$(choose_multi "Which WoW versions will you play? (addons go to each)" "${items[@]}" | paste -sd, -)
    [ -z "$S_FLAVORS" ] && { warn "Nothing picked; using WoW: Forever."; S_FLAVORS=forever; }
  fi
  ok "Flavors: $S_FLAVORS"
}
choose_addons() {
  local -a items=(); local a key on
  for a in "${ADDONS[@]}"; do
    key=${a%%|*}; on=$(printf '%s' "$a" | cut -d'|' -f5)
    if [ -n "$S_ADDONS" ]; then on=0; case ",$S_ADDONS," in *",$key,"*) on=1 ;; esac; fi
    items+=("$key|$(printf '%s' "$a" | cut -d'|' -f2) - $(printf '%s' "$a" | cut -d'|' -f4)|$on")
  done
  S_ADDONS=$(choose_multi "Which addons? (from GitHub releases; skipped where no build exists for a flavor)" "${items[@]}" | paste -sd, -)
  ok "Addons: ${S_ADDONS:-none}"
}

# --- step 3: Proton -------------------------------------------------------------------
step_proton() {
  step 3 "Compatibility tool (Proton) 🍷"
  if [ "$S_COMPAT" = proton_experimental ]; then
    S_COMPAT_NAME=proton_experimental
    ok "Using Proton Experimental (Steam installs it the first time the shortcut runs)"
    save_state; return 0
  fi
  local tag
  tag=$(curl -fsI --max-time 20 "https://github.com/$GE_REPO/releases/latest" | tr -d '\r' | awk -F/ 'tolower($0) ~ /^location:/{print $NF}')
  if [ -z "$tag" ]; then
    step_fail "Couldn't look up the latest GE-Proton release."
    manual "Install GE-Proton yourself" \
      "Open Discover, install ProtonUp-Qt, run it, click Add version, pick GE-Proton (latest)." \
      "Re-run with: --from-step 5 (the script will find it)."
    S_COMPAT_NAME=$(latest_local_ge)
    [ -n "$S_COMPAT_NAME" ] && info "Found an existing $S_COMPAT_NAME; using it." && save_state
    return 1
  fi
  local tools="$STEAM_ROOT/compatibilitytools.d"
  if [ -d "$tools/$tag" ] && [ -f "$tools/$tag/proton" ]; then
    ok "$tag already installed"
    S_COMPAT_NAME=$tag; save_state; return 0
  fi
  local tgz="$CACHE_DIR/$tag.tar.gz" sums="$CACHE_DIR/$tag.sha512sum"
  local base="https://github.com/$GE_REPO/releases/download/$tag"
  if is_dry; then dryp "download $base/$tag.tar.gz, verify sha512, extract to $tools/"; S_COMPAT_NAME=$tag; return 0; fi
  mkdir -p "$CACHE_DIR" "$tools"
  if ! download "$base/$tag.sha512sum" "$sums" >>"$LOG" 2>&1; then
    step_fail "Couldn't download the GE-Proton checksum."; return 1
  fi
  verify_ge() { (cd "$CACHE_DIR" && awk -v f="$tag.tar.gz" '{print $1"  "f}' "$sums" | sha512sum -c - >/dev/null 2>&1); }
  if [ -f "$tgz" ] && verify_ge; then
    ok "Using cached $tag download"
  else
    info "Downloading $tag (~500 MB) 📦"
    if ! curl -fL --retry 3 --connect-timeout 20 -# -o "$tgz.part" "$base/$tag.tar.gz"; then
      step_fail "GE-Proton download failed."; return 1
    fi
    mv "$tgz.part" "$tgz"
    if ! verify_ge; then rm -f "$tgz"; step_fail "GE-Proton checksum didn't match (download corrupted). Re-run to retry."; return 1; fi
    ok "Checksum verified"
  fi
  if spin "Extracting $tag into compatibilitytools.d" tar -xzf "$tgz" -C "$tools"; then
    S_COMPAT_NAME=$tag; save_state
    rm -f "$tgz"
    SUMMARY_DONE+=("Installed $tag")
  else
    step_fail "Couldn't extract GE-Proton (disk full?)."; return 1
  fi
}

# --- step 4: Battle.net installer ------------------------------------------------------
step_bnet_download() {
  step 4 "Battle.net installer ⬇️"
  if [ -f "$BNET_SETUP" ] && [ "$(head -c2 "$BNET_SETUP")" = MZ ]; then
    ok "Already downloaded: $BNET_SETUP"; return 0
  fi
  if is_dry; then dryp "download Battle.net-Setup.exe to $BNET_SETUP"; return 0; fi
  mkdir -p "$DATA_DIR"
  if spin "Downloading Battle.net-Setup.exe" download "$BNET_URL" "$BNET_SETUP" && [ "$(head -c2 "$BNET_SETUP")" = MZ ]; then
    SUMMARY_DONE+=("Downloaded the Battle.net installer")
  else
    rm -f "$BNET_SETUP"
    step_fail "Couldn't download the Battle.net installer."
    manual "Download it yourself" "Open https://www.blizzard.com/download in the browser and download the Windows Battle.net installer." \
      "Move it to: $BNET_SETUP" "Re-run with: --from-step 5"
    return 1
  fi
}

# --- step 5: Steam shortcut ---------------------------------------------------------------
MANUAL_SHORTCUT=0
shortcut_manual_steps() {
  MANUAL_SHORTCUT=1
  manual "Add the shortcut in Steam yourself" \
    "Steam (Desktop Mode) > Games > Add a Non-Steam Game to My Library > Browse > $BNET_SETUP" \
    "Right-click it > Properties > Compatibility > tick 'Force the use of a specific Steam Play compatibility tool' > ${S_COMPAT_NAME:-GE-Proton}" \
    "Launch it, install Battle.net, close it. Then in Properties set TARGET to the quoted path of 'Battle.net Launcher.exe' (find it with: find ~ -iname 'Battle.net Launcher.exe' 2>/dev/null) and START IN to its folder." \
    "Afterwards run: setup.sh --addons-only --wow-dir '<the World of Warcraft folder>'"
}
step_shortcut() {
  step 5 "Steam shortcut + compatibility tool 🧩"
  if [ -z "$S_STEAM_USER" ]; then
    step_fail "No Steam account folder found."; shortcut_manual_steps; return 1
  fi
  if [ -z "$S_COMPAT_NAME" ]; then
    [ "$S_COMPAT" = proton_experimental ] && S_COMPAT_NAME=proton_experimental
    [ -z "$S_COMPAT_NAME" ] && S_COMPAT_NAME=$(latest_local_ge)
    [ -z "$S_COMPAT_NAME" ] && { step_fail "No compatibility tool chosen/installed (step 3)."; shortcut_manual_steps; return 1; }
  fi
  local cfg="$STEAM_ROOT/userdata/$S_STEAM_USER/config"
  local scv="$cfg/shortcuts.vdf" conf="$STEAM_ROOT/config/config.vdf"
  [ -z "$S_APPID" ] && S_APPID=$(py appid "steam-deck-wow:$SHORTCUT_NAME")
  # Re-use the appid of an existing shortcut with our name, so its prefix is kept.
  local got
  if [ -f "$scv" ] && got=$(py shortcut-get "$scv" "$S_APPID" "$SHORTCUT_NAME" 2>/dev/null); then
    S_APPID=${got%%$'\t'*}
    info "Existing shortcut found (appid $S_APPID): ${got#*$'\t'}"
  fi
  local exe="$BNET_SETUP" lp
  lp=$(launcher_path)
  [ -f "$lp" ] && exe=$lp
  [ "$OPT_LAUNCH_SET" = 1 ] && S_LAUNCH_OPTS=$OPT_LAUNCH_OPTS
  if [ ! -f "$conf" ]; then
    step_fail "Steam's config.vdf not found at $conf."; shortcut_manual_steps; return 1
  fi
  if ! close_steam; then
    step_fail "Steam is still open, so its shortcut files can't be edited safely."
    info "Quit Steam (taskbar tray icon > right-click > Exit), then re-run with: --from-step 5"
    shortcut_manual_steps; return 1
  fi
  if is_dry; then
    dryp "add/update '$SHORTCUT_NAME' in $scv (appid $S_APPID, exe $exe)"
    dryp "set CompatToolMapping[$S_APPID] = $S_COMPAT_NAME in $conf"
    return 0
  fi
  backup_file "$scv"; backup_file "$conf"
  mkdir -p "$cfg"
  local r1 r2
  if r1=$(py shortcut-upsert "$scv" "$S_APPID" "$SHORTCUT_NAME" "$exe" "$(dirname "$exe")" "$S_LAUNCH_OPTS" 2>>"$LOG"); then
    ok "Shortcut '$SHORTCUT_NAME' $r1 (appid $S_APPID)"
  else
    step_fail "Couldn't write shortcuts.vdf (backup in $STATE_DIR/backups)."; shortcut_manual_steps; return 1
  fi
  if r2=$(py compat-set "$conf" "$S_APPID" "$S_COMPAT_NAME" 2>>"$LOG"); then
    ok "Compatibility tool $r2: $S_COMPAT_NAME"
  else
    step_fail "Couldn't set the compatibility tool in config.vdf."
    manual "Set it in Steam" "Right-click '$SHORTCUT_NAME' > Properties > Compatibility > force $S_COMPAT_NAME"
  fi
  save_state
  SUMMARY_DONE+=("Steam shortcut '$SHORTCUT_NAME' using $S_COMPAT_NAME")
}

# --- step 6: install Battle.net ------------------------------------------------------------
retarget_shortcut() {
  local lp scv="$STEAM_ROOT/userdata/$S_STEAM_USER/config/shortcuts.vdf" cur
  lp=$(launcher_path)
  cur=$(py shortcut-get "$scv" "$S_APPID" "$SHORTCUT_NAME" 2>/dev/null) || cur=""
  if [ "${cur#*$'\t'}" = "$lp" ]; then ok "Shortcut already points at Battle.net Launcher.exe"; return 0; fi
  if ! close_steam; then
    step_fail "Couldn't close Steam to point the shortcut at the launcher."
    manual "Point the shortcut at the launcher" \
      "Steam > right-click '$SHORTCUT_NAME' > Properties > Shortcut" \
      "TARGET: \"$lp\"" "START IN: $(dirname "$lp")"
    return 1
  fi
  is_dry && { dryp "point shortcut at $lp"; return 0; }
  backup_file "$scv"
  if py shortcut-upsert "$scv" "$S_APPID" "$SHORTCUT_NAME" "$lp" "$(dirname "$lp")" "$S_LAUNCH_OPTS" >>"$LOG" 2>&1; then
    ok "Shortcut now opens Battle.net Launcher.exe directly"
    SUMMARY_DONE+=("Battle.net installed; shortcut points at the launcher")
  else
    step_fail "Couldn't update shortcuts.vdf."; return 1
  fi
}
step_bnet_install() {
  step 6 "Install Battle.net (inside Proton) 🔵"
  if [ "$MANUAL_SHORTCUT" = 1 ] || [ -z "$S_APPID" ]; then
    warn "Shortcut wasn't set up automatically; follow the manual steps above."
    SUMMARY_TODO+=("Install Battle.net via the Steam shortcut (manual steps above)"); return 1
  fi
  local lp; lp=$(launcher_path)
  if [ -f "$lp" ]; then
    ok "Battle.net is already installed in the shortcut's prefix"
    retarget_shortcut; set_bnet_folder || true; start_steam || true; return 0
  fi
  if is_dry; then
    dryp "start Steam, run steam://rungameid/$(gameid) (Battle.net installer under $S_COMPAT_NAME)"
    dryp "wait for $lp, then point the shortcut at it"
    return 0
  fi
  if ! start_steam; then
    step_fail "Couldn't start Steam."
    info "Start Steam yourself, then re-run with: --from-step 6"; return 1
  fi
  say ""
  say "  ${C_BOLD}Opening the Battle.net installer through Steam…${C_0}"
  info "First launch can take a minute or two while Proton sets up (and downloads, for Proton Experimental)."
  info "In the installer: keep the default folder, click Continue, wait for it to finish."
  info "When the Battle.net sign-in window appears, you can sign in now or just close it."
  steam "steam://rungameid/$(gameid)" >/dev/null 2>&1 &
  say ""
  info "Waiting for Battle.net to finish installing (press Enter to stop waiting)…"
  local waited=0 key
  while [ ! -f "$lp" ]; do
    if [ -t 0 ] && read -r -t 5 key 2>/dev/null; then break; fi
    [ -t 0 ] || sleep 5
    waited=$((waited + 5))
    [ $((waited % 60)) -eq 0 ] && info "Still waiting… (${waited}s)"
    [ "$waited" -ge 2700 ] && break
  done
  if [ ! -f "$lp" ]; then
    step_fail "Battle.net Launcher.exe didn't appear in the prefix yet."
    manual "Finish Battle.net" \
      "In Steam, launch '$SHORTCUT_NAME' and let the installer finish." \
      "If the window is blank/black or it bounces back: re-run with --rechoose --from-step 2 and pick the other Proton, or add launch options with --from-step 5 --launch-options '%command% --in-process-gpu'." \
      "Then re-run with: --from-step 6"
    return 1
  fi
  ok "Battle.net installed 🎉"
  say ""
  info "Close every Battle.net window now (the shortcut is about to be switched to the launcher)."
  pause_enter "Press Enter once Battle.net is closed…"
  local i
  for i in $(seq 1 30); do pgrep -f 'Battle\.net.*\.exe' >/dev/null 2>&1 || break; sleep 1; done
  retarget_shortcut
  set_bnet_folder || true
  start_steam || warn "Start Steam yourself."
}

# --- WoW folder discovery --------------------------------------------------------------------
WOW_DIR=""
find_wow_dir() {
  local c
  local -a cands=()
  [ -n "$OPT_WOW_DIR" ] && cands+=("$OPT_WOW_DIR")
  [ -n "$S_WOW_DIR" ] && cands+=("$S_WOW_DIR")
  [ -n "$S_INSTALL_TO" ] && [ "$S_INSTALL_TO" != internal ] && cands+=("$S_INSTALL_TO/Games/World of Warcraft")
  [ -n "$S_APPID" ] && [ -n "$STEAM_ROOT" ] && cands+=("$(prefix_dir)/drive_c/Program Files (x86)/World of Warcraft")
  if [ -n "$STEAM_ROOT" ]; then
    for c in "$STEAM_ROOT"/steamapps/compatdata/*/pfx/drive_c/Program\ Files*/World\ of\ Warcraft; do cands+=("$c"); done
  fi
  for c in "$HOME/Games/World of Warcraft" "$HOME/Applications/World of Warcraft" \
           /run/media/*/World\ of\ Warcraft /run/media/*/*/World\ of\ Warcraft /run/media/*/*/*/World\ of\ Warcraft; do
    cands+=("$c")
  done
  for c in "${cands[@]}"; do
    [ -d "$c" ] || continue
    if compgen -G "$c/_*_" >/dev/null; then WOW_DIR=$c; S_WOW_DIR=$c; save_state; return 0; fi
  done
  [ -n "$OPT_WOW_DIR" ] && [ -d "$OPT_WOW_DIR" ] && { WOW_DIR=$OPT_WOW_DIR; return 0; }
  return 1
}
wow_missing_msg() {
  warn "WoW isn't installed yet (no 'World of Warcraft' folder with game data found)."
  SUMMARY_TODO+=("After WoW finishes downloading, run again with --addons-only (tuning + addons)")
}

# --- step 7: Deck tuning --------------------------------------------------------------------
step_tuning() {
  step 7 "Steam Deck tuning (Config.wtf) ⚙️"
  if ! find_wow_dir; then wow_missing_msg; return 0; fi
  ok "WoW folder: $WOW_DIR"
  local applied=0 f folder wtf q
  local asked=0
  for f in ${S_FLAVORS//,/ }; do
    folder=$(flavor_field "$f" 3) || continue
    [ -d "$WOW_DIR/$folder" ] || { info "$f ($folder) not installed yet; skipped"; continue; }
    if [ -f "$STATE_DIR/tuned-$f" ] && [ "$RETUNE" = 0 ]; then
      ok "$f already tuned (your in-game changes are kept; --retune to apply again)"; continue
    fi
    if [ "$asked" = 0 ]; then
      asked=1
      info "Sets: gamepad on, 40 FPS cap (10 in background), windowed-fullscreen, graphics preset 3-4."
      ask_yn "Apply Steam Deck tuning to Config.wtf? (backs up the old file)" y || { info "Skipped tuning"; return 0; }
    fi
    wtf="$WOW_DIR/$folder/WTF/Config.wtf"
    q=4; [ "$f" = retail ] && q=3
    if is_dry; then dryp "tune $wtf"; continue; fi
    mkdir -p "$(dirname "$wtf")"
    backup_file "$wtf" "$f"
    if py wtf-set "$wtf" GamePadEnable=1 maxFPS=40 maxFPSBk=10 gxMaximize=1 graphicsQuality="$q" >>"$LOG" 2>&1; then
      ok "Tuned $f"; applied=1; date >"$STATE_DIR/tuned-$f"
    else
      step_fail "Couldn't write $wtf"
    fi
  done
  [ "$applied" = 1 ] && SUMMARY_DONE+=("Deck tuning in Config.wtf (gamepad, 40 FPS, preset 3-4)")
  return 0
}

# --- step 8: addons ------------------------------------------------------------------------
install_addon() {
  # install_addon key flavor addons_dir -> 0 ok, 3 no build for flavor, other = error
  local key=$1 fl=$2 dir=$3
  local repo name prefs
  repo=$(addon_field "$key" 3); name=$(addon_field "$key" 2)
  prefs=$(flavor_field "$fl" 4)
  local work="$CACHE_DIR/addons/$fl/$key"
  rm -rf "$work"; mkdir -p "$work"
  if ! download "https://github.com/$repo/releases/latest/download/release.json" "$work/release.json" >>"$LOG" 2>&1; then
    bad "$name: couldn't fetch release info from github.com/$repo"; return 1
  fi
  local pick file ver
  if ! pick=$(py pick "$work/release.json" "$prefs" 2>>"$LOG"); then
    info "$name: no build for $fl yet, skipped"; return 3
  fi
  file=$(printf '%s' "$pick" | cut -f1); ver=$(printf '%s' "$pick" | cut -f2)
  [ "$ver" = "?" ] && ver=$file
  local rec="$STATE_DIR/addons-$fl.txt" prev
  prev=$(grep "^$key " "$rec" 2>/dev/null | head -n1 | cut -d' ' -f2)
  if [ "$prev" = "$ver" ]; then
    local folders allthere=1 d
    folders=$(grep "^$key " "$rec" | head -n1 | cut -d' ' -f3-)
    for d in ${folders//,/ }; do [ -d "$dir/$d" ] || allthere=0; done
    [ "$allthere" = 1 ] && { ok "$name $ver already installed"; return 0; }
  fi
  if is_dry; then dryp "$name $ver: download $file and install into $dir"; return 0; fi
  if ! download "https://github.com/$repo/releases/latest/download/$file" "$work/$file" >>"$LOG" 2>&1; then
    bad "$name: download failed ($file)"; return 1
  fi
  local tops
  if ! tops=$(py unzip "$work/$file" "$work/x" 2>>"$LOG") || [ -z "$tops" ]; then
    bad "$name: couldn't unpack $file"; return 1
  fi
  local t ours bk=""
  ours=$(grep "^$key " "$rec" 2>/dev/null | head -n1 | cut -d' ' -f3-)
  while IFS= read -r t; do
    [ -d "$work/x/$t" ] || continue
    if [ -e "$dir/$t" ]; then
      case ",$ours," in
        *",$t,"*) ;;  # we installed it before: replace (still backed up below)
        *) if ! ask_yn "$t already exists in AddOns (not installed by this script). Replace it? A backup is kept." y; then
             info "Kept your existing $t"; continue
           fi ;;
      esac
      [ -z "$bk" ] && bk="$STATE_DIR/backups/addons-$fl-$(date +%Y%m%d-%H%M%S)" && mkdir -p "$bk"
      mv "$dir/$t" "$bk/" || { bad "$name: couldn't back up $t"; return 1; }
    fi
    mv "$work/x/$t" "$dir/$t" || { bad "$name: couldn't move $t into AddOns"; return 1; }
  done <<<"$tops"
  { grep -v "^$key " "$rec" 2>/dev/null; printf '%s %s %s\n' "$key" "$ver" "$(paste -sd, - <<<"$tops")"; } >"$rec.tmp" && mv "$rec.tmp" "$rec"
  rm -rf "$work"
  ok "$name $ver → $fl${bk:+ (old copy backed up to $bk)}"
}
step_addons() {
  step 8 "Addons 🧰"
  if [ -z "$S_ADDONS" ]; then info "No addons chosen (re-run with --rechoose to pick some)."; print_manual_addons; return 0; fi
  if ! find_wow_dir; then wow_missing_msg; print_manual_addons; return 0; fi
  local f folder dir key n_ok=0 n_fail=0 rc
  for f in ${S_FLAVORS//,/ }; do
    folder=$(flavor_field "$f" 3) || continue
    if [ ! -d "$WOW_DIR/$folder" ]; then
      warn "$f isn't installed yet ($WOW_DIR/$folder missing)"
      SUMMARY_TODO+=("Install $f in Battle.net, then run --addons-only"); continue
    fi
    dir="$WOW_DIR/$folder/Interface/AddOns"
    is_dry || mkdir -p "$dir"
    say "  ${C_BOLD}$f${C_0} ${C_DIM}→ $dir${C_0}"
    for key in ${S_ADDONS//,/ }; do
      addon_field "$key" 1 >/dev/null || continue
      install_addon "$key" "$f" "$dir"; rc=$?
      case "$rc" in 0) n_ok=$((n_ok+1)) ;; 3) ;; *) n_fail=$((n_fail+1)) ;; esac
    done
  done
  [ "$n_ok" -gt 0 ] && SUMMARY_DONE+=("Addons installed or already current: $n_ok")
  if [ "$n_fail" -gt 0 ]; then
    step_fail "$n_fail addon download(s) failed (GitHub rate limit or a renamed release?)."
    info "Re-run with --addons-only later; failed ones are retried, finished ones skipped."
  fi
  print_manual_addons
}
print_manual_addons() {
  local m
  info "Not on GitHub releases (use WowUp-CF, https://wowup.io, or download by hand into Interface/AddOns):"
  for m in "${MANUAL_ADDONS[@]}"; do info "   ${m%%|*}: ${m#*|}"; done
}

# --- summary ---------------------------------------------------------------------------------
summary() {
  printf '\n%s%s━━━ Summary ━━━%s\n' "$C_BOLD" "$C_C" "$C_0"
  logf "=== Summary"
  local s
  for s in "${SUMMARY_DONE[@]}"; do ok "$s"; done
  for s in "${SUMMARY_FAIL[@]}"; do bad "$s"; done
  printf '\n  %sYour turn 🙌%s\n' "$C_BOLD" "$C_0"
  local -a todo=()
  if [ "$ONLY_ADDONS" = 0 ]; then
    todo+=("Switch to Gaming Mode and launch '$SHORTCUT_NAME' from your Library (Non-Steam).")
    todo+=("Sign into Battle.net, pick World of Warcraft > version dropdown > ${S_FLAVORS:-forever} > Install.")
    todo+=("Controller: in the shortcut's controller settings pick the 'Gamepad' template (or browse Community layouts for 'ConsolePort'). In game: Options > Gamepad > enable.")
    todo+=("Performance: Quick Access (…) > Performance > Framerate limit 40, TDP default. Shader pre-caching on (Steam > Settings > Downloads).")
  fi
  for s in "${SUMMARY_TODO[@]}"; do todo+=("$s"); done
  [ "${#todo[@]}" -eq 0 ] && todo+=("Nothing else. Have fun in Azeroth! ⚔️")
  local n=1
  for s in "${todo[@]}"; do printf '     %s%d.%s %s\n' "$C_BOLD" "$n" "$C_0" "$s"; logf "TODO $n. $s"; n=$((n+1)); done
  printf '\n  %sRe-run any time:%s setup.sh --addons-only   (update addons / after the game downloads)\n' "$C_DIM" "$C_0"
  if [ "${#SUMMARY_FAIL[@]}" -gt 0 ]; then
    printf '\n'; stuck_hint
  else
    printf '  %sLog: %s%s\n' "$C_DIM" "$LOG" "$C_0"
  fi
  printf '\n'
}

# shellcheck disable=SC2329  # trap handlers
on_exit() {
  local rc=$?
  if [ "$rc" -ne 0 ] && [ "$rc" -ne 2 ] && [ "$CURRENT_STEP" -gt 0 ]; then
    printf '\n'; bad "Setup stopped during step $CURRENT_STEP (exit $rc)."; stuck_hint
  fi
}
# shellcheck disable=SC2329
on_int() { printf '\n'; warn "Interrupted. Nothing half-written is left behind."; logf "interrupted at step $CURRENT_STEP"; stuck_hint; trap - EXIT; exit 130; }

# --- Battle.net default install folder -----------------------------------------------------
# Battle.net keeps it in drive_c/users/steamuser/AppData/Roaming/Battle.net/Battle.net.config
# (JSON). We look for the existing *InstallPath* key rather than assuming its exact name.
bnet_prefix() { # prints the pfx dir that has Battle.net installed
  local d
  if [ -n "$S_APPID" ] && [ -f "$(launcher_path)" ]; then prefix_dir; return 0; fi
  for d in "$STEAM_ROOT"/steamapps/compatdata/*/pfx; do
    [ -f "$d/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe" ] && { printf '%s\n' "$d"; return 0; }
  done
  return 1
}
drive_letter_for() { # drive_letter_for <pfx> <unix dir> -> "D" if a Proton drive maps to it (or a parent)
  local pfx=$1 dir=$2 l t
  for l in "$pfx"/dosdevices/[a-y]:; do
    [ -L "$l" ] || continue
    t=$(readlink -f "$l" 2>/dev/null) || continue
    [ "$t" = / ] && continue
    case "$dir/" in "$t"/*) basename "$l" | tr -d ':' | tr '[:lower:]' '[:upper:]'; return 0 ;; esac
  done
  return 1
}
set_bnet_folder() {
  printf '\n  %s📁 Battle.net default install folder%s\n' "$C_BOLD" "$C_0"; logf "--- bnet-folder"
  local pfx cfg letter win sub d mf best="" best_free=0
  if [ -z "$S_INSTALL_TO" ]; then   # older runs didn't save a choice: offer the roomiest card
    while IFS= read -r d; do [ -n "$d" ] || continue; mf=$(free_gb_of "$d"); mf=${mf:-0}
      if [ "$mf" -gt "$best_free" ]; then best=$d; best_free=$mf; fi
    done < <(sd_mounts)
    if [ -n "$best" ] && ask_yn "Install games to microSD ${best##*/} (${best_free} GB free)?" y; then
      S_INSTALL_TO=$best; save_state
    else
      S_INSTALL_TO=internal; save_state
    fi
  fi
  if [ "$S_INSTALL_TO" = internal ]; then
    info "WoW is set to install on the internal drive, so Battle.net's default (C:) is right."
    info "To use the microSD card instead: curl -sL is.gd/deckwow | bash -s -- --from-step 2"
    return 0
  fi
  pfx=$(bnet_prefix) || { bad "Battle.net isn't installed in Proton yet. Run setup first."; return 1; }
  cfg="$pfx/drive_c/users/steamuser/AppData/Roaming/Battle.net/Battle.net.config"
  if letter=$(drive_letter_for "$pfx" "$S_INSTALL_TO"); then
    sub=${S_INSTALL_TO#"$(readlink -f "$pfx/dosdevices/$(printf %s "$letter" | tr "[:upper:]" "[:lower:]"):")"}; sub=${sub#/}
    win="$letter:/${sub:+$sub/}Games/"
  else
    win="Z:${S_INSTALL_TO}/Games/"   # Z: is the whole Deck in Proton
  fi
  is_dry && { dryp "set Battle.net default install folder to $win in $cfg"; return 0; }
  mkdir -p "$S_INSTALL_TO/Games" || { bad "Couldn't create $S_INSTALL_TO/Games (card read-only?)"; return 1; }
  if [ ! -f "$cfg" ]; then
    bad "Battle.net's settings file doesn't exist yet."
    info "Open Battle.net from Steam once, sign in, close it, then run: curl -sL is.gd/deckwow | bash -s -- --bnet-folder"
    return 1
  fi
  if pgrep -f 'Battle\.net.*\.exe' >/dev/null 2>&1; then
    warn "Battle.net is open. It rewrites its settings when it closes, so close it first (Battle.net menu > Exit)."
    pause_enter "Press Enter once Battle.net is fully closed…"
    local i; for i in $(seq 1 20); do pgrep -f 'Battle\.net.*\.exe' >/dev/null 2>&1 || break; sleep 1; done
    if pgrep -f 'Battle\.net.*\.exe' >/dev/null 2>&1; then bad "Battle.net is still running."; return 1; fi
  fi
  backup_file "$cfg" bnet >/dev/null
  local out rc
  out=$(python3 -I - "$cfg" "$win" <<'PYEOF'
import json, sys
path, new = sys.argv[1], sys.argv[2]
with open(path, encoding="utf-8-sig") as f:
    data = json.load(f)
found = []
def walk(o, trail):
    if isinstance(o, dict):
        for k, v in o.items():
            if "installpath" in k.lower() and "default" in k.lower() and isinstance(v, str):
                found.append((o, k, trail + [k], v))
            walk(v, trail + [k])
walk(data, [])
if found:
    for o, k, trail, old in found:
        o[k] = new
        print("updated %s: %s -> %s" % (".".join(trail), old, new))
else:
    data.setdefault("Client", {}).setdefault("Install", {})["DefaultInstallPath"] = new
    print("added Client.Install.DefaultInstallPath = %s (no existing key found)" % new)
    sys.stderr.write("NOKEY\n")
with open(path + ".tmp", "w", encoding="utf-8") as f:
    json.dump(data, f, indent=4)
import os; os.replace(path + ".tmp", path)
PYEOF
) 2>"$STATE_DIR/bnet-folder.err"; rc=$?
  logf "bnet-folder: $out"
  if [ "$rc" != 0 ]; then
    bad "Couldn't update Battle.net's settings (backup in $STATE_DIR/backups)."; cat "$STATE_DIR/bnet-folder.err" >>"$LOG"; stuck_hint; return 1
  fi
  ok "Battle.net default install folder → ${win//\//\\}"
  info "$out"
  if grep -q NOKEY "$STATE_DIR/bnet-folder.err"; then
    warn "Battle.net had no default-folder entry yet, so one was added. Check Battle.net > Settings > Downloads shows ${win//\//\\}."
  fi
  SUMMARY_DONE+=("Battle.net will install games to ${win//\//\\} (microSD)")
  return 0
}

# --- --space: is there room for WoW? (read-only) ----------------------------------------------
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
  local need=0 n fl label home_free best="" best_free=0 m mf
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
    printf '  ✅ %sInstall to the default C: folder.%s\n' "$C_G" "$C_0"
  elif [ -n "$best" ] && [ "$best_free" -ge "$need" ]; then
    local win; win="Z:$(printf '%s' "$best/Games" | tr '/' '\\')"
    printf '  👉 %sInstall WoW to the microSD card.%s In the Battle.net install screen:\n' "$C_Y" "$C_0"
    printf '     1. Click %sChange%s next to the install location\n' "$C_BOLD" "$C_0"
    printf '     2. Pick drive %sZ:%s and go to: %s%s%s  (Z: is the whole Deck; make the Games folder if needed)\n' "$C_BOLD" "$C_0" "$C_BOLD" "$win" "$C_0"
    printf '     3. Later, for addons: curl -sL is.gd/deckwow | bash -s -- --addons-only --wow-dir "%s/Games/World of Warcraft"\n' "$best"
  else
    printf '  ⛔ %sNot enough room anywhere yet.%s Free up space or use a bigger microSD card (256 GB+, A2 speed class recommended).\n' "$C_R" "$C_0"
  fi
  [ -n "$STEAM_ROOT" ] || find_steam_root || true
  if [ "${home_free:-0}" -lt "$need" ] && [ -n "$STEAM_ROOT" ]; then
    printf '\n  %sBiggest things on the internal drive:%s\n' "$C_DIM" "$C_0"
    du -sh "$STEAM_ROOT"/steamapps/common/*/ "$STEAM_ROOT"/steamapps/shadercache "$STEAM_ROOT"/steamapps/compatdata "$HOME/Downloads" 2>/dev/null \
      | sort -rh | head -n 6 | sed "s|$HOME|~|; s|^|     |"
    printf '  %sSteam games can be moved to the microSD card: Steam > Settings > Storage.%s\n' "$C_DIM" "$C_0"
  fi
  printf '\n  %sBlizzard lists 128 GB free SSD space for Forever and Retail; Classic sizes are estimates. Battle.net shows the exact size.%s\n\n' "$C_DIM" "$C_0"
}

# --- --status: where did setup get to? (read-only) ---------------------------------------------
status_report() {
  local first_todo=0 detail wd f c
  find_steam_root || true
  [ -n "$S_STEAM_USER" ] || { [ -n "$STEAM_ROOT" ] && S_STEAM_USER=$(find_steam_user); }
  printf '\n%s🧭 WoW on Steam Deck: setup progress%s\n\n' "$C_BOLD" "$C_0"
  row() { # row N state(ok|todo|skip) "label" "detail"
    local m; case "$2" in ok) m="$C_G$I_OK$C_0" ;; skip) m="$C_DIM-$C_0" ;; *) m="$C_R$I_BAD$C_0"; [ "$first_todo" = 0 ] && first_todo=$1 ;; esac
    printf '  %s %sStep %d%s %-24s %s%s%s\n' "$m" "$C_BOLD" "$1" "$C_0" "$3" "$C_DIM" "$4" "$C_0"
    printf 'STATUS step=%s state=%s %s | %s\n' "$1" "$2" "$3" "$4" >>"$STATUS_OUT"
  }
  STATUS_OUT="$STATE_DIR/status.txt"; : >"$STATUS_OUT"
  if [ -f "$LOG" ]; then row 1 ok "Preflight" "Steam: ${STEAM_ROOT:-not found}"; else row 1 todo "Preflight" "setup has never run"; fi
  if [ -n "$S_FLAVORS" ]; then row 2 ok "Choices" "flavors=$S_FLAVORS addons=${S_ADDONS:-none} install-to=${S_INSTALL_TO:-not chosen}"; else row 2 todo "Choices" "none saved"; fi
  if [ "$S_COMPAT" = "ge" ] || [[ "$S_COMPAT_NAME" == GE-Proton* ]]; then
    if [ -n "$STEAM_ROOT" ] && [ -f "$STEAM_ROOT/compatibilitytools.d/$S_COMPAT_NAME/proton" ]; then row 3 ok "Proton" "$S_COMPAT_NAME"; else row 3 todo "Proton" "${S_COMPAT_NAME:-GE-Proton} not installed"; fi
  elif [ -n "$S_COMPAT" ]; then row 3 ok "Proton" "${S_COMPAT_NAME:-$S_COMPAT} (ships with Steam)"
  else row 3 todo "Proton" "not chosen yet"; fi
  if [ -f "$BNET_SETUP" ] && [ "$(head -c2 "$BNET_SETUP")" = MZ ]; then row 4 ok "Battle.net installer" "$BNET_SETUP"; else row 4 todo "Battle.net installer" "not downloaded"; fi
  f="$STEAM_ROOT/userdata/$S_STEAM_USER/config/shortcuts.vdf"
  if [ -n "$S_APPID" ] && [ -f "$f" ] && grep -aqF "$SHORTCUT_NAME" "$f"; then row 5 ok "Steam shortcut" "'$SHORTCUT_NAME' (appid $S_APPID)"; else row 5 todo "Steam shortcut" "not in Steam yet"; fi
  if [ -n "$S_APPID" ] && [ -n "$STEAM_ROOT" ] && [ -f "$(launcher_path)" ]; then row 6 ok "Battle.net installed" "in Proton prefix $S_APPID"; else row 6 todo "Battle.net installed" "launcher not found"; fi
  if find_wow_dir_ro; then wd=$WOW_DIR
    c=$(cd "$wd" && ls -d _*_ 2>/dev/null | tr '\n' ' ')
    if compgen -G "$STATE_DIR/tuned-*" >/dev/null; then row 7 ok "WoW + Deck tuning" "$c in $wd"; else row 7 todo "WoW + Deck tuning" "WoW found ($c), not tuned yet"; fi
    c=0; for f in "$STATE_DIR"/addons-*.txt; do [ -f "$f" ] && c=$((c + $(wc -l <"$f"))); done
    if [ "$c" -gt 0 ]; then row 8 ok "Addons" "$c installed"; elif [ -z "$S_ADDONS" ] && [ -n "$S_FLAVORS" ]; then row 8 skip "Addons" "none chosen"; else row 8 todo "Addons" "not installed"; fi
  else row 7 todo "WoW + Deck tuning" "WoW not downloaded yet (finish it in Battle.net)"; row 8 todo "Addons" "waits for WoW"; fi
  if [ -f "$LOG" ]; then
    local block; block=$(awk '/^===== steam-deck-wow /{b=""} {b=b $0 "\n"} END{printf "%s", b}' "$LOG")
    printf '\n  %sLast run:%s %s\n' "$C_BOLD" "$C_0" "$(printf '%s' "$block" | head -n1 | sed 's/^===== //')"
    detail=$(printf '%s' "$block" | grep -E ' ERR |interrupted at step' | head -n3)
    if [ -n "$detail" ]; then printf '  %sWhat went wrong:%s\n' "$C_R" "$C_0"; printf '%s\n' "$detail" | sed 's/^[0-9-]* [0-9:]* /    /'
    else printf '  %sNo errors in the last run.%s\n' "$C_G" "$C_0"; fi
    printf 'LASTRUN %s\n%s\n' "$(printf '%s' "$block" | head -n1)" "$detail" >>"$STATUS_OUT"
  fi
  printf '\n'
  case "$first_todo" in
    0) printf '  🎉 %sAll done.%s Launch "%s" from Steam.\n' "$C_G" "$C_0" "$SHORTCUT_NAME" ;;
    1) printf '  %sNext:%s curl -sL is.gd/deckwow | bash\n' "$C_BOLD" "$C_0" ;;
    7|8) printf '  %sNext:%s once WoW is downloaded: curl -sL is.gd/deckwow | bash -s -- --addons-only\n' "$C_BOLD" "$C_0" ;;
    *) printf '  %sNext:%s curl -sL is.gd/deckwow | bash -s -- --from-step %s\n' "$C_BOLD" "$C_0" "$first_todo" ;;
  esac
  printf '  %sStuck?%s On any machine with Claude Code: %s%s%s (full log: %s)\n\n' "$C_Y" "$C_0" "$C_BOLD" "$FIX_SKILL" "$C_0" "$LOG"
}
find_wow_dir_ro() { # like find_wow_dir but never saves state
  local save_bak; save_bak=$(declare -f save_state); save_state() { :; }
  find_wow_dir; local r=$?; eval "$save_bak"; return $r
}

main() {
  parse_args "$@"
  if [ "$STATUS" = 1 ]; then mkdir -p "$STATE_DIR"; load_state; status_report; exit 0; fi
  if [ "$SPACE" = 1 ]; then mkdir -p "$STATE_DIR"; load_state; space_report; exit 0; fi
  if [ "$BNET_FOLDER" = 1 ]; then mkdir -p "$STATE_DIR"; load_state; find_steam_root || true; set_bnet_folder; exit $?; fi
  # Running via `curl | bash`? Prompts need the keyboard: read them from the terminal.
  if [ ! -t 0 ] && [ -r /dev/tty ] && [ -w /dev/tty ] && (exec </dev/tty) 2>/dev/null; then exec </dev/tty; fi
  mkdir -p "$STATE_DIR" "$CACHE_DIR"
  {
    printf '\n===== steam-deck-wow %s · %s · args: %s\n' "$SDW_VERSION" "$(date '+%F %T')" "$*"
    printf 'uname: %s\n' "$(uname -a)"
    [ -r /etc/os-release ] && grep -E '^(NAME|VERSION_ID|BUILD_ID)=' /etc/os-release
  } >>"$LOG" 2>/dev/null
  write_py
  trap on_exit EXIT
  trap on_int INT TERM
  load_state
  banner

  step_preflight                                  # always: also finds Steam and gum
  if [ "$FROM_STEP" -le 2 ] || [ -z "$S_FLAVORS" ] || [ "$RECHOOSE" = 1 ] || [ -n "$OPT_FLAVORS" ]; then
    step_choose
  else
    info "Using saved choices: flavors=$S_FLAVORS addons=${S_ADDONS:-none} proton=${S_COMPAT:-?}"
  fi
  [ "$FROM_STEP" -le 6 ] && space_gate             # before any download
  [ "$FROM_STEP" -le 3 ] && step_proton
  [ "$FROM_STEP" -le 4 ] && step_bnet_download
  [ "$FROM_STEP" -le 5 ] && step_shortcut
  [ "$FROM_STEP" -le 6 ] && step_bnet_install
  step_tuning
  step_addons
  CURRENT_STEP=0
  summary
  [ "${#SUMMARY_FAIL[@]}" -eq 0 ]
}

main "$@"; exit $?
