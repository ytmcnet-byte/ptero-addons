
#!/usr/bin/env bash
set -Eeuo pipefail

# Frostyy x ShivamBroOGH
# Pterodactyl Panel v1.11.7
# Uses the requested ytmcnet-byte release archive

VERSION="v1.11.7"
PANEL_DIR="/var/www/pterodactyl"
ARCHIVE_URL="https://github.com/ytmcnet-byte/ptero-addons/releases/download/v1.11.7/panel.tar.gz"
TMP_DIR="$(mktemp -d)"

cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

fail() {
    echo "[ERROR] $*" >&2
    exit 1
}
trap 'fail "Command failed at line $LINENO"' ERR

[[ $EUID -eq 0 ]] || fail "Run as root."
[[ -r /etc/os-release ]] || fail "Cannot detect Linux OS."

. /etc/os-release
OS_ID="${ID,,}"
OS_VERSION="${VERSION_ID%%.*}"

echo "========================================"
echo " Frostyy x ShivamBroOGH"
echo " Pterodactyl Panel ${VERSION}"
echo " OS: ${PRETTY_NAME:-$OS_ID}"
echo "========================================"

case "$OS_ID:$OS_VERSION" in
    debian:11|debian:12|debian:13|ubuntu:22|ubuntu:24|rocky:8|rocky:9|almalinux:8|almalinux:9|rhel:8|rhel:9)
        ;;
    *)
        fail "Unsupported OS/version. Supported: Debian 11-13, Ubuntu 22.04/24.04, Rocky/Alma/RHEL 8-9."
        ;;
esac

if [[ -e "$PANEL_DIR" ]]; then
    fail "$PANEL_DIR already exists. Refusing to overwrite existing files."
fi

echo "[1/6] Installing system dependencies..."

if [[ "$OS_ID" == "debian" || "$OS_ID" == "ubuntu" ]]; then
    export DEBIAN_FRONTEND=noninteractive

    apt-get update
    apt-get install -y ca-certificates curl gnupg lsb-release \
        apt-transport-https software-properties-common

    if [[ "$OS_ID" == "ubuntu" ]]; then
        add-apt-repository -y ppa:ondrej/php
    else
        install -d -m 0755 /usr/share/keyrings
        curl -fsSL https://packages.sury.org/php/apt.gpg \
            | gpg --dearmor --yes \
              -o /usr/share/keyrings/deb.sury.org-php.gpg

        echo "deb [signed-by=/usr/share/keyrings/deb.sury.org-php.gpg] https://packages.sury.org/php/ $(lsb_release -sc) main" \
            > /etc/apt/sources.list.d/php-sury.list
    fi

    apt-get update
    apt-get install -y \
        php8.2-cli php8.2-fpm php8.2-common \
        php8.2-gd php8.2-mysql php8.2-mbstring \
        php8.2-bcmath php8.2-xml php8.2-curl \
        php8.2-zip php8.2-intl \
        curl tar unzip ca-certificates

elif [[ "$OS_ID" == "rocky" || "$OS_ID" == "almalinux" || "$OS_ID" == "rhel" ]]; then
    if command -v dnf >/dev/null 2>&1; then
        PKG="dnf"
    else
        PKG="yum"
    fi

    $PKG install -y curl ca-certificates tar unzip \
        dnf-plugins-core epel-release

    # Enable Remi's PHP 8.2 packages.
    if [[ "$OS_VERSION" == "8" || "$OS_VERSION" == "9" ]]; then
        rpm -Uvh --replacepkgs \
            "https://rpms.remirepo.net/enterprise/remi-release-${OS_VERSION}.rpm"

        $PKG module reset php -y
        $PKG module enable php:remi-8.2 -y
    fi

    $PKG install -y \
        php php-cli php-fpm php-common php-gd \
        php-mysqlnd php-mbstring php-bcmath \
        php-xml php-curl php-zip php-intl

fi

echo "[2/6] Checking PHP version..."

php -r '
$v = PHP_VERSION;
if (version_compare($v, "8.1.0", "<") ||
    version_compare($v, "8.4.0", ">=")) {
    fwrite(STDERR, "Unsupported PHP version for this installer: $v\n");
    exit(1);
}
echo "PHP $v OK\n";
'

echo "[3/6] Installing Composer 2..."

if ! command -v composer >/dev/null 2>&1 ||
   ! composer --version --no-ansi | grep -q 'Composer version 2'; then
    curl -fsSL https://getcomposer.org/installer \
        -o "$TMP_DIR/composer-setup.php"
    php "$TMP_DIR/composer-setup.php" \
        --2 --install-dir=/usr/local/bin --filename=composer
    rm -f "$TMP_DIR/composer-setup.php"
fi

composer --version

echo "[4/6] Downloading requested panel archive..."

curl --fail --location --show-error --retry 3 \
    "$ARCHIVE_URL" -o "$TMP_DIR/panel.tar.gz"

[[ -s "$TMP_DIR/panel.tar.gz" ]] || fail "Empty download."

tar -tzf "$TMP_DIR/panel.tar.gz" > "$TMP_DIR/files.txt" \
    || fail "Invalid archive."

if grep -Eq '(^/|(^|/)\.\.(/|$))' "$TMP_DIR/files.txt"; then
    fail "Unsafe archive paths detected."
fi

grep -Eq '(^|/)artisan$' "$TMP_DIR/files.txt" \
    || fail "Archive does not contain artisan."

mkdir "$TMP_DIR/extracted"
tar --no-same-owner -xzf "$TMP_DIR/panel.tar.gz" \
    -C "$TMP_DIR/extracted"

ARTISAN="$(find "$TMP_DIR/extracted" -maxdepth 4 \
    -type f -name artisan -print -quit)"
[[ -n "$ARTISAN" ]] || fail "artisan missing after extraction."

SOURCE_DIR="$(dirname "$ARTISAN")"
[[ -f "$SOURCE_DIR/composer.json" ]] \
    || fail "composer.json missing."

echo "[5/6] Installing panel files and Composer dependencies..."

mkdir -p "$PANEL_DIR"
cp -a "$SOURCE_DIR"/. "$PANEL_DIR"/
cd "$PANEL_DIR"

COMPOSER_ALLOW_SUPERUSER=1 composer install \
    --no-dev --optimize-autoloader --no-interaction

echo "[6/6] Setting permissions..."

mkdir -p storage bootstrap/cache

if id www-data >/dev/null 2>&1; then
    chown -R www-data:www-data storage bootstrap/cache
elif id nginx >/dev/null 2>&1; then
    chown -R nginx:nginx storage bootstrap/cache
fi

chmod -R 755 storage bootstrap/cache

[[ -f artisan && -f vendor/autoload.php ]] \
    || fail "Final file verification failed."

echo
echo "========================================"
echo " Panel files installed successfully"
echo " Version: ${VERSION}"
echo " Directory: ${PANEL_DIR}"
echo "========================================"
echo
echo "Still required:"
echo "1. Configure MariaDB/MySQL and Redis."
echo "2. Configure .env and generate APP_KEY."
echo "3. Run database migrations and create admin."
echo "4. Configure Nginx/Apache, queue, cron and HTTPS."
echo "Follow the Pterodactyl v1 installation guide."
