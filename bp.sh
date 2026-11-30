#!/bin/bash

# Ensure script is run as root
if [ "$EUID" -ne 0 ]; then
  echo "❌ Kripya is script ko root user se run karein (sudo -i)."
  exit 1
fi

# Pterodactyl main directory (default: /var/www/pterodactyl)
PANEL_DIR="/var/www/pterodactyl"

if [ ! -d "$PANEL_DIR" ]; then
  echo "❌ Pterodactyl panel directory nahi mili: $PANEL_DIR"
  echo "Kripya apne panel path ko check karein."
  exit 1
fi

echo "=========================================="
echo "    Blueprint Framework Management Tool   "
echo "=========================================="
echo "1) Install / Update Blueprint"
echo "2) Uninstall Blueprint"
echo "3) Exit"
echo "=========================================="
read -p "Apna option select karein (1-3): " choice

case $choice in
  1)
    echo "📥 Blueprint download kiya ja raha hai..."
    cd /tmp
    curl -LO "https://github.com/BlueprintFramework/framework/releases/download/beta-2024-08/beta-2024-08.zip"
    
    if [ ! -f "beta-2024-08.zip" ]; then
      echo "❌ Download fail ho gaya. URL ya internet connection check karein."
      exit 1
    fi

    echo "📂 Files ko panel directory me unzip kiya ja raha hai..."
    cd "$PANEL_DIR"
    unzip -o /tmp/beta-2024-08.zip
    
    echo "🔧 Permissions aur dependencies set ki ja rahi hain..."
    chmod -R 755 storage bootstrap/cache
    
    # Run blueprint installation command if available in package
    if [ -f "bash blueprint.sh" ]; then
      bash blueprint.sh
    else
      php artisan migrate --force
      composer install --no-dev --optimize-autoloader
    fi

    # Clear cache
    php artisan view:clear
    php artisan config:clear

    echo "🧹 Cleanup..."
    rm -f /tmp/beta-2024-08.zip

    echo "✅ Blueprint Framework safalta-poorvak install/update ho gaya hai!"
    ;;
  
  2)
    echo "⚠️ Blueprint uninstall kiya ja raha hai..."
    cd "$PANEL_DIR"
    
    if [ -f "blueprint.sh" ]; then
      bash blueprint.sh uninstall
    else
      echo "❌ Uninstall script nahi mili. Kripya manual cleanup karein."
    fi
    
    php artisan view:clear
    php artisan config:clear
    echo "✅ Blueprint uninstall process poora ho gaya."
    ;;
  
  3)
    echo "Exiting..."
    exit 0
    ;;
  
  *)
    echo "❌ Galat option select kiya gaya. Kripya dobara try karein."
    exit 1
    ;;
esac
