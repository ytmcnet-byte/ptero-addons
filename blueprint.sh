#!/usr/bin/env bash
set -Eeuo pipefail

PANEL="/var/www/pterodactyl"
API="https://api.github.com/repos/ytmcnet-byte/ptero-addons/contents/thame/Extension?ref=main"
RAW="https://raw.githubusercontent.com/ytmcnet-byte/ptero-addons/main/thame/Extension"

APPLY=0
ALLOW_LEGACY=0
ALLOW_CUSTOM=0

for arg in "$@"; do
  case "$arg" in
    --apply) APPLY=1 ;;
    --allow-legacy) ALLOW_LEGACY=1 ;;
    --allow-custom) ALLOW_CUSTOM=1 ;;
    *) echo "Unknown option: $arg"; exit 1 ;;
  esac
done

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

# Extensions previously reported as successfully installed.
KEEP_IDS=(
  consolelogs huxregister lyrdyannounce mclogs modrinthbrowser
  motdmaker playerlisting pzmm resourcealerts resourcemanager
  serverbackgrounds simplefavicons stats translations votifiertester
)

# These previously failed or had an installer error.
RETRY_IDS=(
  aichat blueserverproperties privacymanager
  pterodactylpanelban urldownloader
)

if [[ $EUID -ne 0 ]]; then
  echo "Run as root: sudo bash $0"
  exit 1
fi

for cmd in curl jq unzip zip python3 blueprint; do
  command -v "$cmd" >/dev/null || {
    echo "Missing command: $cmd"
    exit 1
  }
done

[[ -d "$PANEL" ]] || {
  echo "Panel directory not found: $PANEL"
  exit 1
}

TMP="$(mktemp -d)"
BACKUP="$PANEL/oghost-backup-$(date +%Y%m%d-%H%M%S)"
LOG="$PANEL/oghost-blueprint-install.log"

cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

cd "$PANEL"

echo "======================================"
echo " OGHOST BLUEPRINT REPAIR INSTALLER"
echo " Packages: ${#FILES[@]}"
echo " Mode: $([[ $APPLY -eq 1 ]] && echo INSTALL || echo DRY RUN)"
echo "======================================"

curl -fsSL "$API" -o "$TMP/list.json"
jq -e 'type == "array"' "$TMP/list.json" >/dev/null

# Download, validate, normalize archive layout and read metadata.
# If conf.yml is inside one common top-level folder, strip that folder.
inspect_package() {
  python3 - "$1" "$2" <<'PY'
import sys, zipfile, re, pathlib

src, dst = sys.argv[1], sys.argv[2]

def fail(msg):
    print("ERROR: " + msg, file=sys.stderr)
    sys.exit(1)

try:
    z = zipfile.ZipFile(src)
except Exception as e:
    fail("Invalid ZIP: " + str(e))

files = [i for i in z.infolist() if not i.is_dir()]
if not files:
    fail("Empty archive")

for i in files:
    p = pathlib.PurePosixPath(i.filename)
    if p.is_absolute() or ".." in p.parts or "\\" in i.filename:
        fail("Unsafe archive path: " + i.filename)

confs = [i.filename for i in files
         if pathlib.PurePosixPath(i.filename).name == "conf.yml"]

if len(confs) != 1:
    fail("Expected exactly one conf.yml, found %d" % len(confs))

conf_path = confs[0]
prefix = conf_path[:-len("conf.yml")]

if prefix:
    if not all(i.filename.startswith(prefix) for i in files):
        fail("Nested conf.yml but archive has files outside common folder")
    strip_prefix = prefix
else:
    strip_prefix = ""

conf_text = z.read(conf_path).decode("utf-8", "replace")

m = re.search(
    r"(?ms)^info:\s*\n(.*?)(?=^[A-Za-z_][A-Za-z0-9_-]*\s*:|\Z)",
    conf_text
)
if not m:
    fail("Missing info section in conf.yml")

info = m.group(1)

def scalar(key):
    m = re.search(
        r"(?m)^\s+" + re.escape(key) +
        r":\s*[\"']?([^\"'\s#]+)", info
    )
    return m.group(1).strip() if m else ""

identifier = scalar("identifier")
target = scalar("target") or "unknown"

if not re.fullmatch(r"[A-Za-z0-9_-]+", identifier):
    fail("Missing or invalid info.identifier")

compat = []
cm = re.search(r"(?m)^\s+compatibility:\s*(?:\n|$)", info)
if cm:
    tail = info[cm.end():]
    for line in tail.splitlines():
        if re.match(r"^\s+[A-Za-z_][A-Za-z0-9_-]*\s*:", line):
            break
        item = re.match(r"^\s+-\s*[\"']?([^\"'\s#]+)", line)
        if item:
            compat.append(item.group(1))

custom = any(
    pathlib.PurePosixPath(i.filename).name.lower()
    in ("install.sh", "setup.sh", "install.php", "setup.php", "install.py")
    for i in files
)

# Write normalized archive.
try:
    with zipfile.ZipFile(dst, "w", compression=zipfile.ZIP_DEFLATED) as out:
        seen = set()
        for i in files:
            name = i.filename
            if strip_prefix:
                name = name[len(strip_prefix):]
            if not name or name in seen:
                fail("Duplicate or invalid archive entry: " + name)
            seen.add(name)
            info_out = zipfile.ZipInfo(name)
            info_out.external_attr = i.external_attr
            info_out.compress_type = zipfile.ZIP_DEFLATED
            out.writestr(info_out, z.read(i.filename))
except Exception as e:
    fail("Could not normalize archive: " + str(e))

print(identifier)
print(target)
print(",".join(compat))
print("yes" if custom else "no")
PY
}

declare -a IDS=()
declare -a TARGETS=()
declare -a COMPATS=()
declare -a CUSTOMS=()
declare -a NORMALIZED=()

echo
echo "Checking all 22 packages..."

for FILE in "${FILES[@]}"; do
  if ! jq -e --arg f "$FILE" \
    '.[] | select(.name == $f and .type == "file")' \
    "$TMP/list.json" >/dev/null; then
    echo "MISSING FROM REPOSITORY: $FILE"
    exit 1
  fi

  PKG="$TMP/$FILE"
  OUT="$TMP/normalized-$FILE"

  curl -fsSL "$RAW/$FILE" -o "$PKG"

  META="$TMP/meta-$FILE"
  if ! inspect_package "$PKG" "$OUT" > "$META"; then
    echo "PACKAGE VALIDATION FAILED: $FILE"
    exit 1
  fi

  mapfile -t M < "$META"
  ID="${M[0]}"
  TARGET="${M[1]}"
  COMPAT="${M[2]}"
  CUSTOM="${M[3]}"

  IDS+=("$ID")
  TARGETS+=("$TARGET")
  COMPATS+=("$COMPAT")
  CUSTOMS+=("$CUSTOM")
  NORMALIZED+=("$OUT")

  echo "OK: $FILE"
  echo "    Identifier: $ID"
  echo "    Target: $TARGET"
  [[ -n "$COMPAT" ]] && echo "    Compatibility: $COMPAT"
  [[ "$CUSTOM" == "yes" ]] && echo "    Contains custom installer"
done

echo
echo "All package archives passed structural validation."

if [[ $APPLY -eq 0 ]]; then
  echo
  echo "DRY RUN ONLY. Nothing was installed."
  echo "For installation, use:"
  echo "sudo bash $0 --apply --allow-legacy --allow-custom"
  exit 0
fi

echo
echo "WARNING: Custom installers can execute panel-level code."
echo "Legacy targets may not work with Blueprint beta-2026-08."
echo "Make a complete panel and database backup first."
read -r -p 'Type INSTALL to continue: ' ANSWER
[[ "$ANSWER" == "INSTALL" ]] || exit 0

mkdir -p "$BACKUP/packages" "$BACKUP/extensions"

# Set writable cache paths for Corepack/npm/Yarn child processes.
PANEL_OWNER="$(stat -c '%U' "$PANEL")"
PANEL_GROUP="$(stat -c '%G' "$PANEL")"
CACHE="/var/www/.cache/oghost-blueprint"

mkdir -p "$CACHE/corepack" "$CACHE/npm" "$CACHE/yarn"
chown -R "$PANEL_OWNER:$PANEL_GROUP" "$CACHE"
chmod -R u+rwX,g+rwX "$CACHE"

export COREPACK_HOME="$CACHE/corepack"
export XDG_CACHE_HOME="$CACHE"
export npm_config_cache="$CACHE/npm"
export YARN_CACHE_FOLDER="$CACHE/yarn"

echo
echo "Installing packages..."
INSTALLED=0
SKIPPED=0

for i in "${!IDS[@]}"; do
  ID="${IDS[$i]}"
  TARGET="${TARGETS[$i]}"
  COMPAT="${COMPATS[$i]}"
  CUSTOM="${CUSTOMS[$i]}"
  PKG="${NORMALIZED[$i]}"

  # Preserve the 15 previously successful extensions.
  KEEP=0
  for K in "${KEEP_IDS[@]}"; do
    [[ "$ID" == "$K" ]] && KEEP=1
  done

  if [[ $KEEP -eq 1 ]]; then
    echo "KEEP: $ID (previously reported installed)"
    ((SKIPPED+=1))
    continue
  fi

  # Retry known failed packages even if a partial extension folder exists.
  RETRY=0
  for R in "${RETRY_IDS[@]}"; do
    [[ "$ID" == "$R" ]] && RETRY=1
  done

  EXT_DIR="$PANEL/.blueprint/extensions/$ID"

  if [[ $RETRY -eq 0 && -d "$EXT_DIR" ]]; then
    echo "SKIP: $ID (extension directory already exists)"
    ((SKIPPED+=1))
    continue
  fi

  # Require explicit opt-in for packages not declaring compatibility.
  COMPAT_OK=0
  [[ "$TARGET" == "beta-2026-08" ]] && COMPAT_OK=1
  [[ ",$COMPAT," == *",beta-2026-08,"* ]] && COMPAT_OK=1

  if [[ $COMPAT_OK -eq 0 && $ALLOW_LEGACY -ne 1 ]]; then
    echo "BLOCKED: $ID targets $TARGET; no beta-2026-08 compatibility declared."
    ((SKIPPED+=1))
    continue
  fi

  if [[ "$CUSTOM" == "yes" && $ALLOW_CUSTOM -ne 1 ]]; then
    echo "BLOCKED: $ID contains a custom installer. Use --allow-custom."
    ((SKIPPED+=1))
    continue
  fi

  echo
  echo "Installing $ID (source target: $TARGET)"

  if [[ -f "$PANEL/$ID.blueprint" ]]; then
    cp -a "$PANEL/$ID.blueprint" "$BACKUP/packages/"
  fi

  if [[ -d "$EXT_DIR" ]]; then
    cp -a "$EXT_DIR" "$BACKUP/extensions/"
  fi

  # Blueprint expects the package filename to match its identifier.
  cp "$PKG" "$PANEL/$ID.blueprint"

  if ! blueprint -install "$ID" 2>&1 | tee -a "$LOG"; then
    echo
    echo "FAILED: $ID"
    echo "Stopped to avoid cascading failures."
    echo "Backup: $BACKUP"
    echo "Log: $LOG"
    exit 1
  fi

  echo "INSTALL COMMAND COMPLETED: $ID"
  ((INSTALLED+=1))
done

echo
echo "======================================"
echo "Completed install commands: $INSTALLED"
echo "Skipped/kept: $SKIPPED"
echo "Backup: $BACKUP"
echo "Log: $LOG"
echo "======================================"
echo "Check the panel and Laravel logs."
