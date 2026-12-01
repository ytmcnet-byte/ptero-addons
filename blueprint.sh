#!/usr/bin/env bash
# OGHOST - Install every *.blueprint extension in the selected GitHub directory.
set -uo pipefail

REPO_API="https://api.github.com/repos/ytmcnet-byte/ptero-addons/contents/thame/Extension?ref=main"
PANEL_DIR="${1:-/var/www/pterodactyl}"
WORK_DIR="$(mktemp -d -t oghost-blueprint-XXXXXX)"
BACKUP_DIR=""

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
log(){ printf "${BLUE}[OGHOST]${NC} %s\n" "$*"; }
ok(){ printf "${GREEN}[OK]${NC} %s\n" "$*"; }
warn(){ printf "${YELLOW}[WARN]${NC} %s\n" "$*"; }
die(){ printf "${RED}[ERROR]${NC} %s\n" "$*" >&2; exit 1; }
cleanup(){ rm -rf "$WORK_DIR"; }
trap cleanup EXIT

command -v curl >/dev/null 2>&1 || die "curl missing."
command -v python3 >/dev/null 2>&1 || die "python3 missing."
command -v unzip >/dev/null 2>&1 || die "unzip missing."

[[ -d "$PANEL_DIR" ]] || die "Panel directory not found: $PANEL_DIR"
PANEL_DIR="$(cd "$PANEL_DIR" && pwd)"
[[ -f "$PANEL_DIR/artisan" ]] || die "$PANEL_DIR is not a Pterodactyl panel directory (artisan missing)."

if command -v blueprint >/dev/null 2>&1; then
    BLUEPRINT="$(command -v blueprint)"
elif [[ -x "$PANEL_DIR/blueprint.sh" ]]; then
    BLUEPRINT="$PANEL_DIR/blueprint.sh"
else
    die "Blueprint CLI not found. Install Blueprint Framework first."
fi

log "Fetching extension list from GitHub..."
curl -fsSL --retry 3 --connect-timeout 15 "$REPO_API" -o "$WORK_DIR/list.json" \
    || die "Could not fetch GitHub directory listing."

# Download only files ending in .blueprint. Other files/folders are ignored.
python3 - "$WORK_DIR/list.json" "$WORK_DIR/download-list.txt" <<'PY'
import json, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
if not isinstance(data, list):
    raise SystemExit("GitHub API did not return a directory listing.")
items = [
    x for x in data
    if x.get("type") == "file"
    and x.get("name", "").lower().endswith(".blueprint")
    and x.get("download_url")
]
with open(sys.argv[2], "w", encoding="utf-8") as f:
    for item in items:
        # URLs and names from GitHub API; reject line breaks/tabs.
        name = item["name"]
        url = item["download_url"]
        if any(c in name + url for c in "\r\n\t"):
            continue
        f.write(name + "\t" + url + "\n")
print(len(items))
PY
LIST_STATUS=$?
[[ "$LIST_STATUS" -eq 0 ]] || die "Could not parse GitHub file list."

TOTAL="$(wc -l < "$WORK_DIR/download-list.txt" | tr -d ' ')"
[[ "$TOTAL" -gt 0 ]] || die "No .blueprint packages found in the GitHub folder."

BACKUP_DIR="$PANEL_DIR/.oghost-extension-backups/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP_DIR"

log "Found $TOTAL Blueprint extension packages."
log "Panel directory: $PANEL_DIR"
log "Backups: $BACKUP_DIR"
printf '\n'
warn "Extensions are third-party code and run with panel privileges. Review/trust them and keep a database + panel backup."
printf '\n'

INSTALLED=0
FAILED=0
INDEX=0

while IFS=$'\t' read -r FILENAME URL; do
    [[ -n "$FILENAME" && -n "$URL" ]] || continue
    INDEX=$((INDEX + 1))
    PACKAGE="$WORK_DIR/$FILENAME"

    log "[$INDEX/$TOTAL] Downloading $FILENAME"
    if ! curl -fL --retry 3 --connect-timeout 15 "$URL" -o "$PACKAGE"; then
        warn "Download failed: $FILENAME"
        FAILED=$((FAILED + 1))
        continue
    fi

    if ! unzip -tq "$PACKAGE" >/dev/null 2>&1; then
        warn "Invalid Blueprint archive: $FILENAME"
        FAILED=$((FAILED + 1))
        continue
    fi

    # Read Blueprint's declared identifier from conf.yml, rather than relying
    # on filenames that may contain version suffixes.
    IDENTIFIER="$(
        unzip -p "$PACKAGE" conf.yml 2>/dev/null |
        sed -nE 's/^[[:space:]]*identifier:[[:space:]]*["'\'']?([A-Za-z0-9_-]+)["'\'']?[[:space:]]*$/\1/p' |
        head -n 1
    )"

    if [[ -z "$IDENTIFIER" ]]; then
        warn "Could not read identifier from conf.yml: $FILENAME"
        FAILED=$((FAILED + 1))
        continue
    fi

    # Save an existing same-named package before replacing it.
    if [[ -f "$PANEL_DIR/$FILENAME" ]]; then
        cp -a "$PANEL_DIR/$FILENAME" "$BACKUP_DIR/$FILENAME" \
            || { warn "Could not back up $FILENAME; skipping."; FAILED=$((FAILED + 1)); continue; }
    fi

    if ! install -m 0644 "$PACKAGE" "$PANEL_DIR/$FILENAME"; then
        warn "Could not copy $FILENAME into panel directory."
        FAILED=$((FAILED + 1))
        continue
    fi

    log "Installing identifier: $IDENTIFIER"
    if (cd "$PANEL_DIR" && "$BLUEPRINT" -install "$IDENTIFIER"); then
        ok "$IDENTIFIER installed."
        INSTALLED=$((INSTALLED + 1))
    else
        warn "Blueprint install failed for $IDENTIFIER. Continuing with remaining packages."
        FAILED=$((FAILED + 1))
    fi
    printf '\n'
done < "$WORK_DIR/download-list.txt"

printf '%s\n' "========== OGHOST INSTALL SUMMARY =========="
ok "Installed: $INSTALLED"
if [[ "$FAILED" -gt 0 ]]; then
    warn "Failed/skipped: $FAILED"
    warn "Check the Blueprint CLI output and Laravel logs."
    exit 2
fi
ok "All downloaded extensions were processed."
log "Backup directory: $BACKUP_DIR"
