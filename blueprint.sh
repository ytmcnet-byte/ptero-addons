
#!/usr/bin/env bash
# ==========================================================
# FROSTYY Blueprint Installer
# Blueprint Framework beta-2024-08
# Made by Frostyy | Ronak | Shivambroog
# Debian / Ubuntu | Root access required
# ==========================================================

set -Eeuo pipefail
umask 022

VERSION="beta-2024-08"
PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"
BACKUP_DIR="/var/backups/blueprint-frostyy"
WORK_DIR="$(mktemp -d)"
ZIP="$WORK_DIR/blueprint.zip"

URL="https://sourceforge.net/projects/blueprintframework/files/${VERSION}/${VERSION}.zip/download"
SHA256="b0c91cd757be0d2737eb4953a9186344170fe0acb595f3506f3e6e1566c7eb8a"

trap 'rm -rf "$WORK_DIR"' EXIT
trap 'echo; echo "[ERROR] Script failed at line $LINENO. Check the message above."; exit 1' ERR

info() { echo -e "\n[INFO] $*"; }
warn() { echo "[WARN] $*"; }
die()  { echo "[ERROR] $*" >&2; exit 1; }

[[ "$EUID" -eq 0 ]] || die "Run as root: sudo bash install.sh"
[[ -f "$PANEL_DIR/artisan" && -f "$PANEL_DIR/package.json" ]] \
  || die "Panel not found at $PANEL_DIR. Set PANEL_DIR to the real panel directory."

command -v apt-get >/dev/null 2>&1 || die "Debian/Ubuntu with apt is required."

echo "=========================================="
echo " FROSTYY | Blueprint $VERSION Installer"
echo " Panel: $PANEL_DIR"
echo "=========================================="

info "Installing required system packages..."
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl wget git gnupg unzip zip \
  tar rsync python3 build-essential

info "Installing Node.js 22..."
install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
  | gpg --dearmor --yes -o /etc/apt/keyrings/nodesource.gpg
chmod 0644 /etc/apt/keyrings/nodesource.gpg

echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_22.x nodistro main" \
  > /etc/apt/sources.list.d/nodesource.list

apt-get update
apt-get install -y nodejs

NODE_VERSION="$(node -p 'process.versions.node.split(".")[0]')"
[[ "$NODE_VERSION" -ge 22 ]] || die "Node.js 22+ required; detected $(node -v)"

info "Installing Yarn..."
npm install --global yarn
command -v yarn >/dev/null 2>&1 || die "Yarn installation failed."

info "Downloading Blueprint $VERSION..."
curl -fL --retry 3 --connect-timeout 20 "$URL" -o "$ZIP"

info "Verifying archive checksum..."
echo "$SHA256  $ZIP" | sha256sum -c - \
  || die "Checksum mismatch. Download is not trusted; stopping."

unzip -tq "$ZIP" || die "Downloaded file is not a valid ZIP archive."
unzip -Z1 "$ZIP" | grep -qx 'blueprint.sh' \
  || die "Expected blueprint.sh at archive root; archive layout is unexpected."

info "Checking disk space..."
df -h "$PANEL_DIR"

info "Creating a full panel backup..."
mkdir -p "$BACKUP_DIR"
BACKUP_FILE="$BACKUP_DIR/panel-$(date +%Y%m%d-%H%M%S).tar.gz"
tar -czf "$BACKUP_FILE" -C "$(dirname "$PANEL_DIR")" "$(basename "$PANEL_DIR")"
echo "Backup saved: $BACKUP_FILE"

info "Saving current Blueprint configuration if present..."
if [[ -f "$PANEL_DIR/.blueprintrc" ]]; then
  cp -a "$PANEL_DIR/.blueprintrc" "$WORK_DIR/blueprintrc.old"
fi

info "Extracting Blueprint into the detected panel directory..."
unzip -oq "$ZIP" -d "$PANEL_DIR"
[[ -f "$PANEL_DIR/blueprint.sh" ]] || die "blueprint.sh missing after extraction."
chmod +x "$PANEL_DIR/blueprint.sh"

info "Configuring Blueprint..."
if [[ ! -f "$PANEL_DIR/.blueprintrc" ]]; then
  cat > "$PANEL_DIR/.blueprintrc" <<'EOF'
WEBUSER="www-data";
OWNERSHIP="www-data:www-data";
USERSHELL="/bin/bash";
EOF
fi

info "Checking Node.js and Yarn versions..."
node -v
npm -v
yarn -v

info "Installing panel JavaScript dependencies..."
cd "$PANEL_DIR"
yarn install

info "Setting panel ownership..."
if id www-data >/dev/null 2>&1; then
  chown www-data:www-data "$PANEL_DIR/.blueprintrc"
fi

info "Running Blueprint installer..."
bash "$PANEL_DIR/blueprint.sh"

info "Checking Blueprint CLI..."
if [[ -x /usr/local/bin/blueprint ]]; then
  echo "Blueprint CLI installed at /usr/local/bin/blueprint"
else
  warn "CLI shortcut not found; inspect the installer output above."
fi

echo
echo "=========================================="
echo " Script finished."
echo " Panel: $PANEL_DIR"
echo " Backup: $BACKUP_FILE"
echo "=========================================="
echo "If Blueprint reports a fatal error, do not rerun blindly."
echo "Save the complete terminal output for troubleshooting."
