#!/bin/bash

# Check if dialog is installed, if not try to install it or use basic menu
if ! command -v dialog &> /dev/null; then
    echo "Installing required dependency 'dialog'..."
    apt-get update && apt-get install -y dialog
fi

while true; do
    CHOICE=$(dialog --clear \
                --backtitle "SHIVAMBROOG × Frostyy × Ronak" \
                --title "Ptero-Addons Manager" \
                --menu "Please select an option below:" \
                15 50 3 \
                "1" "Install Addons" \
                "2" "Uninstall Addons" \
                "3" "Exit" \
                2>&1 >/dev/tty)

    clear

    case $CHOICE in
        1)
            echo "Starting Installation..."
            bash <(curl -s https://raw.githubusercontent.com/ytmcnet-byte/ptero-addons/refs/heads/main/install.sh)
            echo ""
            read -p "Press [Enter] key to return to menu..."
            ;;
        2)
            echo "Starting Uninstallation..."
            bash <(curl -s https://raw.githubusercontent.com/ytmcnet-byte/ptero-addons/refs/heads/main/uninstall.sh)
            echo ""
            read -p "Press [Enter] key to return to menu..."
            ;;
        3)
            echo "Exiting... Thanks for using SHIVAMBROOG × Frostyy × Ronak script!"
            exit 0
            ;;
        *)
            echo "Invalid option or cancelled."
            exit 1
            ;;
    esac
done
