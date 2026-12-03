#!/bin/bash

# Colors for UI
RED='\033[0;31m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
MAGENTA='\033[0;35m'
WHITE='\033[1;37m'
NC='\033[0m' # No Color

# Check if running as root
if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}[!] Please run this script as root (sudo bash installer.sh)${NC}"
  exit 1
fi

clear
echo -e "${CYAN}================================================================${NC}"
echo -e "${YELLOW}    Checking & Installing Pterodactyl Addon Dependencies...     ${NC}"
echo -e "${CYAN}================================================================${NC}"

# Update system & install basic tools
apt-get update -y
apt-get install -y curl git unzip tar software-properties-common ca-certificates gnupg

# Install Node.js (v20 LTS) & Yarn (Required for Pterodactyl frontend builds)
if ! command -v node &> /dev/null; then
    echo -e "${YELLOW}[*] Installing Node.js 20 LTS...${NC}"
    mkdir -p /etc/apt/keyrings
    curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg
    echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_20.x nodistro main" | tee /etc/apt/sources.list.d/nodesource.list
    apt-get update -y
    apt-get install -y nodejs
fi

if ! command -v yarn &> /dev/null; then
    echo -e "${YELLOW}[*] Installing Yarn...${NC}"
    npm install -g yarn
fi

echo -e "${GREEN}[✓] All dependencies are ready! Launching GUI...${NC}"
sleep 2

# Function to display custom Banner & Menu
show_menu() {
    clear
    echo -e "${CYAN}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║                                                              ║${NC}"
    echo -e "${CYAN}║         ${MAGENTA}★  SHIVAMBROOG × Frostyy × Ronak  ★${CYAN}                  ║${NC}"
    echo -e "${CYAN}║              ${WHITE}Pterodactyl Addons Installer${CYAN}                    ║${NC}"
    echo -e "${CYAN}║                                                              ║${NC}"
    echo -e "${CYAN}╠══════════════════════════════════════════════════════════════╣${NC}"
    echo -e "${CYAN}║                                                              ║${NC}"
    echo -e "${CYAN}║   ${GREEN}[1]${WHITE} Install Addons                                         ${CYAN}║${NC}"
    echo -e "${CYAN}║   ${RED}[2]${WHITE} Uninstall Addons                                       ${CYAN}║${NC}"
    echo -e "${CYAN}║   ${YELLOW}[0]${WHITE} Exit                                                   ${CYAN}║${NC}"
    echo -e "${CYAN}║                                                              ║${NC}"
    echo -e "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
}

# Main Loop
while true; do
    show_menu
    read -p "$(echo -e ${YELLOW}"Enter your choice [1, 2, or 0]: "${NC})" choice

    case $choice in
        1)
            echo -e "\n${GREEN}[*] Starting Addons Installation...${NC}\n"
            bash <(curl -s https://raw.githubusercontent.com/ytmcnet-byte/ptero-addons/refs/heads/main/install.sh)
            echo ""
            read -p "$(echo -e ${CYAN}"Press [Enter] to return to main menu..."${NC})"
            ;;
        2)
            echo -e "\n${RED}[*] Starting Addons Uninstallation...${NC}\n"
            bash <(curl -s https://raw.githubusercontent.com/ytmcnet-byte/ptero-addons/refs/heads/main/uninstall.sh)
            echo ""
            read -p "$(echo -e ${CYAN}"Press [Enter] to return to main menu..."${NC})"
            ;;
        0)
            echo -e "\n${MAGENTA}Thanks for using SHIVAMBROOG × Frostyy × Ronak Installer! Goodbye.${NC}"
            exit 0
            ;;
        *)
            echo -e "\n${RED}[!] Invalid option! Please choose 1, 2, or 0.${NC}"
            sleep 2
            ;;
    esac
done
