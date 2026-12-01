
#!/usr/bin/env bash
set -Eeuo pipefail

# Frostyy x ShivamBroOGH
# Pterodactyl Panel v1.11.7
# Archive: ytmcnet-byte/ptero-addons

VERSION="v1.11.7"
PANEL_DIR="/var/www/pterodactyl"
ARCHIVE_URL="https://github.com/ytmcnet-byte/ptero-addons/releases/download/v1.11.7/panel.tar.gz"
TMP_DIR="$(mktemp -d)"

cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

fail() {
    echo "[ERROR] $*" >&2
    exit 1
}

trap 'fail "Command failed at line $LINENO"' ERR

echo "======================================"
echo " Frostyy x ShivamBroOGH"
echo " Pterodactyl Panel $VERSION"
echo "======================================"

[[ $EUID -eq 0 ]] || fail "Run this script as root."
[[ -f /etc/debian_version ]] || fail "Debian is required."
grep -q '^12' /etc/debian_version \
    || fail "This script is configured for Debian 12."

if [[ -e "$PANEL_DIR" ]]; then
    if [[ -f "$PANEL_DIR/artisan" ]]; then
        fail "Existing panel detected. Aborting to protect its files."
    fi
    fail "$PANEL_DIR already exists. Inspect or back it up first."
fi

echo "[1/6] Installing PHP and system dependencies..."

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y \
    ca-certificates curl tar \
    php8.2-cli php8.2-fpm php8.2-common \
    php8.2-gd php8.2-mysql php8.2-mbstring \
    php8.2-bcmath php8.2-xml php8.2-curl \
    php8.2-zip php8.2-intl php8.2-sqlite3 \
    composer

echo "[2/6] Checking PHP extensions..."

php -r '
$extensions = [
    "curl", "gd", "mbstring", "mysqli", "openssl",
    "pdo_mysql", "tokenizer", "xml", "zip", "bcmath"
];
$missing = [];
foreach ($extensions as $ext) {
    if (!extension_loaded($ext)) $missing[] = $ext;
}
if ($missing) {
    fwrite(STDERR, "Missing extensions: " . implode(", ", $missing) . PHP_EOL);
    exit(1);
}
'

composer --version

echo "[3/6] Downloading your specified archive..."

curl --fail --location --show-error \
    --retry 3 --retry-delay 2 \
    "$ARCHIVE_URL" -o "$TMP_DIR/panel.tar.gz"

[[ -s "$TMP_DIR/panel.tar.gz" ]] \
    || fail "Downloaded archive is empty."

echo "[4/6] Validating archive..."

tar -tzf "$TMP_DIR/panel.tar.gz" \
    > "$TMP_DIR/archive-list.txt" \
    || fail "Download is not a valid gzip tar archive."

if grep -Eq '(^/|(^|/)\.\.(/|$))' "$TMP_DIR/archive-list.txt"; then
    fail "Archive contains unsafe paths."
fi

grep -Eq '(^|/)artisan$' "$TMP_DIR/archive-list.txt" \
    || fail "Archive does not contain artisan."

mkdir -p "$TMP_DIR/extracted"
tar --no-same-owner -xzf "$TMP_DIR/panel.tar.gz" \
    -C "$TMP_DIR/extracted"

ARTISAN_PATH="$(find "$TMP_DIR/extracted" -maxdepth 4 \
    -type f -name artisan -print -quit)"

[[ -n "$ARTISAN_PATH" ]] \
    || fail "artisan missing after extraction."

SOURCE_DIR="$(dirname "$ARTISAN_PATH")"

[[ -f "$SOURCE_DIR/composer.json" ]] \
    || fail "composer.json missing from archive."

echo "[5/6] Installing panel files..."

mkdir -p "$PANEL_DIR"
cp -a "$SOURCE_DIR"/. "$PANEL_DIR"/
cd "$PANEL_DIR"

composer install \
    --no-dev \
    --optimize-autoloader \
    --no-interaction

echo "[6/6] Setting initial permissions..."

mkdir -p storage bootstrap/cache
chown -R www-data:www-data storage bootstrap/cache
chmod -R 755 storage bootstrap/cache

[[ -f artisan ]] || fail "Final verification failed: artisan missing."
[[ -f vendor/autoload.php ]] \
    || fail "Composer autoload files are missing."

echo
echo "======================================"
echo " PANEL FILES INSTALLED"
echo " Version: $VERSION"
echo " Directory: $PANEL_DIR"
echo "======================================"
echo
echo "Next: configure database, APP_URL, APP_KEY,"
echo "migrations, admin account, queue, cron,"
echo "web server and HTTPS using the official guide."
