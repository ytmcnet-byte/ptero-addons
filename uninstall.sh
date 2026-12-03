#!/usr/bin/env bash
set -uo pipefail

PANEL="/var/www/pterodactyl"
API="https://api.github.com/repos/ytmcnet-byte/ptero-addons/contents/thame/Extension?ref=main"
RAW="https://raw.githubusercontent.com/ytmcnet-byte/ptero-addons/main/thame/Extension"

FILES=(
  "Xsubdomains.blueprint"
  "blueserverproperties-v1.11.2.blueprint"
  "chat-assistant.blueprint"
  "consolelogs.blueprint"
  "huxregister.blueprint"
  "lyrdyannounce.blueprint"
  "mclogs.blueprint"
  "modrinthbrowser.blueprint"
  "motdmaker.blueprint"
  "playerlisting.blueprint"
  "privacymanager.blueprint"
  "pterodactylpanelban-v1.1.3.blueprint"
  "pzmm.blueprint"
  "resourcealerts.blueprint"
  "resourcemanager.blueprint"
  "serverbackgrounds.blueprint"
  "simplefavicons.blueprint"
  "stats.blueprint"
  "translations.blueprint"
  "urldownloader-v1.1.1.blueprint"
  "vanillatweaks.blueprint"
  "votifiertester.blueprint"
)

if [[ $EUID -ne 0 ]]; then
  echo "Please run with sudo."
  exit 1
fi

for cmd in curl jq python3 unzip blueprint; do
  command -v "$cmd" >/dev/null || {
    echo "Missing dependency: $cmd"
    exit 1
  }
done

[[ -d "$PANEL" ]] || {
  echo "Panel directory not found."
  exit 1
}

cd "$PANEL"

TMP="$(mktemp -d)"
LOG="$PANEL/oghost-uninstall-$(date +%Y%m%d-%H%M%S).log"
BACKUP="$PANEL/oghost-uninstall-backup-$(date +%Y%m%d-%H%M%S)"

trap 'rm -rf "$TMP"' EXIT

echo "Fetching extension repository..."
curl -fsSL "$API" -o "$TMP/list.json"

jq -e 'type == "array"' "$TMP/list.json" >/dev/null || exit 1

# Read the actual identifier from each archive's conf.yml.
get_id() {
python3 - "$1" <<'PY'
import sys, zipfile, re

try:
    z = zipfile.ZipFile(sys.argv[1])
    names = [n for n in z.namelist()
             if n.endswith("conf.yml") and not n.endswith("/")]
    if len(names) != 1:
        raise ValueError("Expected exactly one conf.yml")

    content = z.read(names[0]).decode("utf-8", "replace")

    info = re.search(
        r"(?ms)^info:\s*\n(.*?)(?=^[A-Za-z_][A-Za-z0-9_-]*\s*:|\Z)",
        content
    )
    if not info:
        raise ValueError("Missing info section")

    match = re.search(
        r"(?m)^\s+identifier:\s*[\"']?([A-Za-z0-9_-]+)",
        info.group(1)
    )
    if not match:
        raise ValueError("Missing identifier")

    print(match.group(1))

except Exception as e:
    print("ERROR: " + str(e), file=sys.stderr)
    sys.exit(1)
PY
}

declare -a IDS=()
declare -a PKGS=()

echo "Reading 22 package identifiers..."

for FILE in "${FILES[@]}"; do
  if ! jq -e --arg f "$FILE" \
    '.[] | select(.name == $f and .type == "file")' \
    "$TMP/list.json" >/dev/null; then
    echo "Repository file missing: $FILE"
    exit 1
  fi

  PKG="$TMP/$FILE"

  if ! curl -fsSL "$RAW/$FILE" -o "$PKG"; then
    echo "Download failed: $FILE"
    exit 1
  fi

  if ! unzip -tq "$PKG" >/dev/null 2>&1; then
    echo "Invalid package: $FILE"
    exit 1
  fi

  ID="$(get_id "$PKG")" || {
    echo "Cannot read identifier: $FILE"
    exit 1
  }

  for EXISTING in "${IDS[@]}"; do
    [[ "$EXISTING" == "$ID" ]] && {
      echo "Duplicate identifier: $ID"
      exit 1
    }
  done

  IDS+=("$ID")
  PKGS+=("$FILE")

  echo "$FILE -> $ID"
done

echo
echo "All ${#IDS[@]} identifiers validated."
echo
echo "WARNING: This will uninstall matching extensions."
echo "A complete panel and database backup is recommended."
read -r -p 'Type REMOVE-ALL to continue: ' CONFIRM

[[ "$CONFIRM" == "REMOVE-ALL" ]] || {
  echo "Cancelled."
  exit 0
}

mkdir -p "$BACKUP"

SUCCESS=0
FAILED=0

echo "Starting extension removal..." | tee -a "$LOG"

for i in "${!IDS[@]}"; do
  ID="${IDS[$i]}"
  FILE="${PKGS[$i]}"
  EXT="$PANEL/.blueprint/extensions/$ID"

  echo
  echo "================================"
  echo "Extension: $ID"
  echo "Package: $FILE"
  echo "================================"

  if [[ ! -d "$EXT" ]]; then
    echo "Not found in standard extension directory; trying Blueprint CLI."
  else
    cp -a "$EXT" "$BACKUP/"
  fi

  if blueprint -remove "$ID" 2>&1 | tee -a "$LOG"; then
    echo "REMOVE COMMAND COMPLETED: $ID" | tee -a "$LOG"
    ((SUCCESS+=1))
  else
    echo "REMOVE FAILED: $ID" | tee -a "$LOG"
    ((FAILED+=1))
  fi
done

echo
echo "================================"
echo "UNINSTALL SUMMARY"
echo "Commands completed: $SUCCESS"
echo "Commands failed: $FAILED"
echo "Backup: $BACKUP"
echo "Log: $LOG"
echo "================================"
echo "Review the log and check the panel."
