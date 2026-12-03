
#!/bin/bash

# ==========================================
# PTERODACTYL EXTENSIONS INSTALLER
# Made by SHIVAMBROOG × Frostyy × Ronak
# ==========================================

set -Eeuo pipefail

UNINSTALL_URL="https://raw.githubusercontent.com/ytmcnet-byte/ptero-addons/refs/heads/main/uninstall.sh"
INSTALL_URL="https://raw.githubusercontent.com/ytmcnet-byte/ptero-addons/refs/heads/main/install.sh"

TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

RED='\033[0;31m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RESET='\033[0m'

clear

echo -e "${CYAN}"
echo "=============================================="
echo "       PTERODACTYL EXTENSIONS INSTALLER"
echo "=============================================="
echo " Made by SHIVAMBROOG × Frostyy × Ronak"
echo "=============================================="
echo -e "${RESET}"

if ! command -v curl >/dev/null 2>&1; then
    echo -e "${RED}ERROR: curl is required.${RESET}"
    exit 1
fi

echo -e "${YELLOW}[1/4] Downloading Uninstaller...${RESET}"

if ! curl -fLsS "$UNINSTALL_URL" -o "$TEMP_DIR/uninstall.sh"; then
    echo -e "${RED}Failed to download uninstall.sh${RESET}"
    exit 1
fi

echo -e "${GREEN}Uninstaller downloaded!${RESET}"

echo -e "${YELLOW}[2/4] Downloading Installer...${RESET}"

if ! curl -fLsS "$INSTALL_URL" -o "$TEMP_DIR/install.sh"; then
    echo -e "${RED}Failed to download install.sh${RESET}"
    exit 1
fi

echo -e "${GREEN}Installer downloaded!${RESET}"

echo
echo -e "${CYAN}Both scripts downloaded successfully.${RESET}"
echo

read -r -p "Do you want to uninstall existing extensions first? (y/n): " CONFIRM

if [[ "$CONFIRM" =~ ^[Yy]$ ]]; then
    echo -e "${YELLOW}[3/4] Running Uninstaller...${RESET}"
    bash "$TEMP_DIR/uninstall.sh"
    echo -e "${GREEN}Uninstaller completed.${RESET}"
else
    echo -e "${YELLOW}Skipping uninstall.${RESET}"
fi

echo
read -r -p "Continue with extension installation? (y/n): " CONFIRM

if [[ "$CONFIRM" =~ ^[Yy]$ ]]; then
    echo -e "${YELLOW}[4/4] Running Installer...${RESET}"
    bash "$TEMP_DIR/install.sh"
    echo -e "${GREEN}Extensions installation completed!${RESET}"
else
    echo -e "${YELLOW}Installation cancelled.${RESET}"
fi

echo
echo -e "${CYAN}=============================================="
echo " Made by SHIVAMBROOG × Frostyy × Ronak"
echo "        OGHOST EXTENSIONS INSTALLER"
echo "=============================================="
echo -e "${RESET}"
