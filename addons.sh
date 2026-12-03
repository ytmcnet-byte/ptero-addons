#!/usr/bin/env bash
set -Eeuo pipefail

# ==========================================
# OGHOST BLUEPRINT MANAGER
# MADE BY SHIVAMBROOG x Frostyy x Ronak
# ==========================================

PANEL="/var/www/pterodactyl"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

INSTALL_URL=""
UNINSTALL_URL=""

RED='\033[0;31m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RESET='\033[0m'

line() {
  echo -e "${CYAN}==========================================${RESET}"
}

valid_url() {
  [[ "$1" =~ ^https://raw\.githubusercontent\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/[A-Za-z0-9_./-]+\.sh$ ]]
}

download_script() {
  local URL="$https://raw.githubusercontent.com/ytmcnet-byte/ptero-addons/refs/heads/main/install.sh"
  local DEST="$https://raw.githubusercontent.com/ytmcnet-byte/ptero-addons/refs/heads/main/uninstall.sh"

  valid_url "$URL" || {
    echo -e "${RED}Invalid GitHub Raw URL.${RESET}"
    return 1
  }

  curl -fLsS --max-time 60 "$URL" -o "$DEST"

  [[ -s "$DEST" ]] || {
    echo "Downloaded file is empty."
    return 1
  }

  bash -n "$DEST" || {
    echo "Bash syntax check failed."
    return 1
  }

  echo -e "${GREEN}Download and syntax check successful.${RESET}"
  sha256sum "$DEST"
}

if [[ $EUID -ne 0 ]]; then
  echo "Please run with sudo."
  exit 1
fi

clear

line
echo -e "${GREEN}"
echo "       OGHOST BLUEPRINT MANAGER"
echo " MADE BY SHIVAMBROOG x Frostyy x Ronak"
echo -e "${RESET}"
line

echo
echo "Enter Installer GitHub Raw URL:"
read -r INSTALL_URL

echo
echo "Enter Uninstaller GitHub Raw URL:"
read -r UNINSTALL_URL

echo
echo "Validating both URLs..."

valid_url "$INSTALL_URL" || {
  echo "Invalid installer URL."
  exit 1
}

valid_url "$UNINSTALL_URL" || {
  echo "Invalid uninstaller URL."
  exit 1
}

echo
echo "Downloading scripts..."

INSTALL_FILE="$TMP/installer.sh"
UNINSTALL_FILE="$TMP/uninstaller.sh"

download_script "$INSTALL_URL" "$INSTALL_FILE"
download_script "$UNINSTALL_URL" "$UNINSTALL_FILE"

line
echo "          SELECT OPERATION"
line

echo
echo "1. Install Blueprint Extensions"
echo "2. Uninstall Blueprint Extensions"
echo "3. Exit"
echo

read -r -p "Select option [1-3]: " CHOICE

case "$CHOICE" in
  1)
    SELECTED="$INSTALL_FILE"
    ACTION="INSTALL"
    ;;
  2)
    SELECTED="$UNINSTALL_FILE"
    ACTION="UNINSTALL"
    ;;
  3)
    echo "Exited."
    exit 0
    ;;
  *)
    echo "Invalid selection."
    exit 1
    ;;
esac

echo
line
echo -e "${YELLOW}WARNING: $ACTION operation selected.${RESET}"
echo "Panel: $PANEL"
echo "Selected script: $SELECTED"
echo
echo "Remote scripts execute with root privileges."
echo "Inspect the downloaded script before continuing."
line

read -r -p "Type $ACTION to continue: " CONFIRM

[[ "$CONFIRM" == "$ACTION" ]] || {
  echo "Cancelled."
  exit 0
}

echo
echo "Executing selected script..."
echo

bash "$SELECTED"

STATUS=$?

echo
if [[ $STATUS -eq 0 ]]; then
  echo -e "${GREEN}Operation completed successfully.${RESET}"
else
  echo -e "${RED}Operation failed with exit code $STATUS.${RESET}"
  exit "$STATUS"
fi
