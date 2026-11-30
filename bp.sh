
#!/bin/bash

if [ "$EUID" -ne 0 ]; then
  echo "❌ Kripya is script ko root user se run karein (sudo -i)."
  exit 1
fi

PANEL_DIR="/var/www/pterodactyl"
if [ ! -d "$PANEL_DIR" ]; then
  # Agar panel directory current workspace me hai (jaise Github Codespaces)
  PANEL_DIR="$(pwd)"
fi

echo "📂 Panel Directory: $PANEL_DIR"
cd "$PANEL_DIR"

echo "📥 Blueprint download kiya ja raha hai..."
curl -LO "https://github.com/BlueprintFramework/framework/releases/download/beta-2024-08/beta-2024-08.zip"

echo "unzip kiya ja raha hai..."
unzip -o beta-2024-08.zip

chmod -R 755 storage bootstrap/cache

echo "🔧 Composer dependencies update ki ja rahi hain..."
composer update --no-dev --ignore-platform-reqs

echo "🚀 Blueprint installation script chalayi ja rahi hai..."
bash blueprint.sh

php artisan view:clear
php artisan config:clear

rm -f beta-2024-08.zip
echo "✅ Blueprint Framework safalta-poorvak install ho gaya hai!"
