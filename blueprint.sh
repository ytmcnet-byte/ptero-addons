
#!/usr/bin/env bash
set -Eeuo pipefail

# ============================================================
# FROSTY BLUEPRINT INSTALLER
# Made by Frostyy | Ronak | ShivamBroog
# Blueprint release: beta-2024-08
# ============================================================

VERSION="beta-2024-08"
PANEL_DIR="${FROSTY_PANEL_DIR:-/var/www/pterodactyl}"
LOG="/tmp/frosty-blueprint-installer.log"
WORK=""
BACKUP_DIR="/var/backups/frosty-blueprint"

# GitHub release asset name is release.zip.
GITHUB_URL="https://github.com/BlueprintFramework/framework/releases/download/beta-2024-08/beta-2024-08.zip"
MIRROR_URL="https://github.com/BlueprintFramework/framework/releases/download/beta-2024-08/beta-2024-08.zip"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RESET='\033[0m'

info() { echo -e "${CYAN}[INFO]${RESET} $*"; }
ok()   { echo -e "${GREEN}[OK]${RESET} $*"; }
warn() { echo -e "${YELLOW}[WARN]${RESET} $*"; }
fail() { echo -e "${RED}[ERROR]${RESET} $*" >&2; }
pause() { read -rp "Press Enter to continue..." _ || true; }

cleanup() {
    [[ -n "${WORK:-}" && -d "${WORK:-}" ]] && rm -rf -- "$WORK"
}
trap cleanup EXIT

require_root() {
    if [[ $EUID -ne 0 ]]; then
        fail "Root access is required to install Blueprint into a system-wide Pterodactyl panel."
        fail "Run this installer using sudo or as root."
        exit 1
    fi
}

detect_panel() {
    if [[ -f "$PANEL_DIR/artisan" ]]; then
        return 0
    fi

    for d in /var/www/pterodactyl /var/www/panel /srv/pterodactyl; do
        if [[ -f "$d/artisan" ]]; then
            PANEL_DIR="$d"
            return 0
        fi
    done

    fail "Pterodactyl panel was not found."
    read -rp "Enter the absolute panel directory (or Enter to cancel): " input || true
    [[ -n "${input:-}" && -f "$input/artisan" ]] || {
        fail "Invalid panel directory."
        return 1
    }

    PANEL_DIR="$input"
}

install_dependencies() {
    info "Installing required system packages..."

    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y ca-certificates curl git gnupg unzip zip wget tar

    if ! command -v node >/dev/null 2>&1 ||
       [[ "$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)" -lt 18 ]]; then

        info "Installing Node.js 22..."
        install -d -m 0755 /etc/apt/keyrings

        curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key |
            gpg --dearmor --yes -o /etc/apt/keyrings/nodesource.gpg

        chmod 0644 /etc/apt/keyrings/nodesource.gpg

        echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_22.x nodistro main" \
            > /etc/apt/sources.list.d/nodesource.list

        apt-get update
        apt-get install -y nodejs
    fi

    command -v node >/dev/null 2>&1 || {
        fail "Node.js installation failed."
        return 1
    }

    if ! command -v yarn >/dev/null 2>&1; then
        info "Installing Yarn..."
        npm install --global yarn
    fi

    command -v yarn >/dev/null 2>&1 || {
        fail "Yarn installation failed."
        return 1
    }

    ok "Node: $(node -v)"
    ok "Yarn: $(yarn --version)"
}

download_release() {
    local archive="$WORK/blueprint.zip"

    info "Downloading Blueprint $VERSION..."

    if curl -fLsS --retry 2 --connect-timeout 15 --max-time 180 \
        "$GITHUB_URL" -o "$archive"; then
        info "Downloaded from GitHub."
    else
        warn "GitHub download failed; trying the release mirror."

        if ! curl -fLsS --retry 2 --connect-timeout 15 --max-time 180 \
            "$MIRROR_URL" -o "$archive"; then
            fail "Both download sources failed."
            return 1
        fi
    fi

    if ! unzip -tq "$archive" >/dev/null 2>&1; then
        fail "Downloaded file is not a valid ZIP archive."
        return 1
    fi

    if ! unzip -Z1 "$archive" | grep -qx 'blueprint.sh'; then
        fail "Archive does not contain blueprint.sh at its root."
        fail "The release archive layout may have changed."
        return 1
    fi

    ok "Release archive verified."
}

make_backup() {
    local stamp
    stamp="$(date +%Y%m%d-%H%M%S)"
    local destination="$BACKUP_DIR/panel-$stamp.tar.gz"

    mkdir -p "$BACKUP_DIR"

    info "Creating panel backup..."
    warn "The backup excludes storage, vendor, node_modules and .git."

    tar -czf "$destination" \
        --exclude='./storage' \
        --exclude='./vendor' \
        --exclude='./node_modules' \
        --exclude='./.git' \
        -C "$PANEL_DIR" .

    ok "Backup created: $destination"
}

install_blueprint() {
    detect_panel || return 1

    if [[ -x /usr/local/bin/blueprint ]]; then
        warn "A Blueprint CLI already exists."
        read -rp "Continue with a fresh release installation? [y/N]: " ans || true
        [[ "${ans:-}" =~ ^[Yy]$ ]] || return 0
    fi

    echo
    info "Panel: $PANEL_DIR"
    info "Blueprint version: $VERSION"
    warn "Make sure you have a separate database and user-data backup."
    read -rp "Continue? [y/N]: " ans || true
    [[ "${ans:-}" =~ ^[Yy]$ ]] || return 0

    WORK="$(mktemp -d /tmp/frosty-blueprint-XXXXXX)"

    install_dependencies || return 1
    download_release || return 1

    make_backup || {
        fail "Backup failed. Installation cancelled."
        return 1
    }

    info "Installing panel JavaScript dependencies..."
    (
        cd "$PANEL_DIR"
        yarn install
    ) 2>&1 | tee -a "$LOG"

    info "Extracting Blueprint release..."
    unzip -o "$WORK/blueprint.zip" -d "$PANEL_DIR" 2>&1 | tee -a "$LOG"

    [[ -f "$PANEL_DIR/blueprint.sh" ]] || {
        fail "blueprint.sh is missing after extraction."
        return 1
    }

    chmod +x "$PANEL_DIR/blueprint.sh"

    cat > "$PANEL_DIR/.blueprintrc" <<'BPRC'
WEBUSER="www-data";
OWNERSHIP="www-data:www-data";
USERSHELL="/bin/bash";
BPRC

    chown www-data:www-data "$PANEL_DIR/.blueprintrc"

    info "Running Blueprint's installer..."
    (
        cd "$PANEL_DIR"
        bash ./blueprint.sh
    ) 2>&1 | tee -a "$LOG"

    if [[ -x /usr/local/bin/blueprint ]] ||
       command -v blueprint >/dev/null 2>&1; then
        ok "Blueprint installer finished."
        if command -v blueprint >/dev/null 2>&1; then
            blueprint -v || true
        fi
    else
        warn "The CLI was not detected. Check the log and setup output."
        warn "Log: $LOG"
        return 1
    fi
}

repair_blueprint() {
    detect_panel || return 1

    WORK="$(mktemp -d /tmp/frosty-blueprint-repair-XXXXXX)"
    download_release || return 1

    warn "Repair may overwrite Blueprint-managed panel files."
    read -rp "Create a backup and continue? [y/N]: " ans || true
    [[ "${ans:-}" =~ ^[Yy]$ ]] || return 0

    make_backup || return 1

    info "Restoring Blueprint release files..."
    unzip -o "$WORK/blueprint.zip" -d "$PANEL_DIR" 2>&1 | tee -a "$LOG"

    [[ -f "$PANEL_DIR/blueprint.sh" ]] || {
        fail "blueprint.sh is missing."
        return 1
    }

    chmod +x "$PANEL_DIR/blueprint.sh"

    info "Running Blueprint setup..."
    (
        cd "$PANEL_DIR"
        bash ./blueprint.sh
    ) 2>&1 | tee -a "$LOG"

    ok "Repair process completed. Check the output above."
}

uninstall_blueprint() {
    detect_panel || return 1

    warn "Uninstalling can break extensions that depend on Blueprint."
    warn "This action removes Blueprint files, not third-party extensions."
    read -rp "Type REMOVE to confirm: " ans || true
    [[ "${ans:-}" == "REMOVE" ]] || return 0

    local provider="$PANEL_DIR/app/Providers/AppServiceProvider.php"

    if [[ -f "$provider" ]]; then
        cp -a "$provider" "$provider.frosty-backup"
        warn "Provider backed up to $provider.frosty-backup"
        warn "Review Blueprint hooks manually before removing them."
    fi

    rm -rf -- "$PANEL_DIR/.blueprint"
    rm -f -- "$PANEL_DIR/.blueprintrc"
    rm -f -- /usr/local/bin/blueprint

    warn "Blueprint data and CLI removed."
    warn "Provider hooks and extension-specific files need manual review."
    warn "A full panel restore may be needed if the panel no longer boots."
}

main_menu() {
    while true; do
        clear 2>/dev/null || true
        echo -e "${CYAN}"
        echo "================================================"
        echo "       FROSTY BLUEPRINT INSTALLER"
        echo "       Made by Frostyy | Ronak | ShivamBroog"
        echo "================================================"
        echo -e "${RESET}"
        echo " Blueprint version: $VERSION"
        echo " Panel directory:   $PANEL_DIR"
        echo
        echo " [1] Install Blueprint"
        echo " [2] Repair Blueprint"
        echo " [3] Uninstall Blueprint"
        echo " [4] Exit"
        echo
        read -rp "Select [1-4]: " choice || return 0

        case "$choice" in
            1) install_blueprint; pause ;;
            2) repair_blueprint; pause ;;
            3) uninstall_blueprint; pause ;;
            4) exit 0 ;;
            *) warn "Invalid choice."; sleep 1 ;;
        esac
    done
}

require_root
touch "$LOG"
main_menu
