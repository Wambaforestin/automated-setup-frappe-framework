#!/bin/bash
# ==============================================================================
# Automated Frappe Framework Bare-Metal Setup (Native Linux - Ubuntu/Debian)
# Version: Native Local / Frappe v15 / Time Tracking / Browserslist Fix
# ==============================================================================

# Stop script on first error
set -e

PROJECT_NAME=${1:-"frappe-dev"}

# --- Global Stopwatch ---
GLOBAL_START=$(date +%s)

# --- UI Helpers ---
function get_timestamp() {
    local now=$(date +%s)
    local diff=$((now - GLOBAL_START))
    echo "$((diff / 60))m $((diff % 60))s"
}

function write_info() { echo -e "\033[0;36m[INFO]\033[0m $1"; }
function write_ok() { echo -e "\033[0;32m[OK]\033[0m $1"; }
function write_warn() { echo -e "\033[0;33m[WARN]\033[0m $1"; }
function write_err() { echo -e "\033[0;31m[ERROR]\033[0m $1"; }
function write_step() {
    if [ -n "$2" ]; then
        echo -e "\033[0;32m[✓]\033[0m $1 ($2)"
    else
        echo -e "\033[0;32m[✓]\033[0m $1"
    fi
}

# --- 1. System & OS Check ---
write_info "Verifying OS compatibility..."
if [ ! -f /etc/debian_version ]; then
    write_err "This native setup script is designed for Debian/Ubuntu based systems."
    write_err "For other OS, please adapt the package manager commands (apt-get)."
    exit 1
fi

# Ask for sudo password upfront
sudo -v
# Keep sudo alive during the script execution
while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2>/dev/null &

# --- 2. Location Setup ---
# Try to install on the Desktop if it exists, otherwise use Home directory.
TARGET_DIR="$HOME/Desktop"
if [ ! -d "$TARGET_DIR" ]; then
    TARGET_DIR="$HOME"
fi
cd "$TARGET_DIR"
PROJECT_DIR="$TARGET_DIR/$PROJECT_NAME"

write_info "Project will be installed in: $PROJECT_DIR"
if [ -d "$PROJECT_DIR" ]; then
    write_warn "Directory $PROJECT_NAME already exists! Removing it for a fresh install..."
    rm -rf "$PROJECT_DIR"
fi

# --- 3. Install System Dependencies ---
STEP_START=$(date +%s)
write_info "Installing System Dependencies (Python, Redis, MariaDB, etc.)..."

sudo apt-get update -y
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
    curl git python3-dev python3-venv python3-pip pipx \
    redis-server mariadb-server mariadb-client libmariadb-dev \
    wkhtmltopdf xvfb libfontconfig build-essential software-properties-common

STEP_END=$(date +%s)
write_step "System dependencies installed" "$(( (STEP_END - STEP_START) / 60 ))m $(( (STEP_END - STEP_START) % 60 ))s"

# --- 4. Install Node.js & Yarn ---
STEP_START=$(date +%s)
write_info "Installing Node.js 18 and Yarn..."

if ! command -v node &> /dev/null || [[ $(node -v) != v18* ]]; then
    curl -fsSL https://deb.nodesource.com/setup_18.x | sudo -E bash -
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y nodejs
fi
sudo npm install -g yarn

STEP_END=$(date +%s)
write_step "Node.js & Yarn ready" "$(( (STEP_END - STEP_START) / 60 ))m $(( (STEP_END - STEP_START) % 60 ))s"

# --- 5. Configure MariaDB ---
STEP_START=$(date +%s)
write_info "Configuring MariaDB for Frappe..."

# Inject Frappe required settings into MariaDB configuration
sudo bash -c 'cat > /etc/mysql/mariadb.conf.d/frappe.cnf <<EOF
[mysqld]
character-set-client-handshake = FALSE
character-set-server = utf8mb4
collation-server = utf8mb4_unicode_ci

[mysql]
default-character-set = utf8mb4
EOF'

# Restart service to apply changes
sudo systemctl restart mariadb
sudo systemctl enable mariadb

# Set root password for MariaDB (used later by bench new-site)
sudo mysql -u root -e "ALTER USER 'root'@'localhost' IDENTIFIED BY 'frappe'; FLUSH PRIVILEGES;" || true

STEP_END=$(date +%s)
write_step "MariaDB configured" "$(( (STEP_END - STEP_START) / 60 ))m $(( (STEP_END - STEP_START) % 60 ))s"

# --- 6. Install Frappe Bench CLI ---
STEP_START=$(date +%s)
write_info "Installing Frappe Bench CLI..."

# Use pipx to install bench globally without breaking Debian/Ubuntu Python environments
pipx ensurepath
export PATH="$HOME/.local/bin:$PATH"
pipx install frappe-bench --force

STEP_END=$(date +%s)
write_step "Bench CLI installed" "$(( (STEP_END - STEP_START) / 60 ))m $(( (STEP_END - STEP_START) % 60 ))s"

# --- 7. Initialize Frappe Bench ---
STEP_START=$(date +%s)
write_info "Initializing Frappe Bench (Version 15)..."

bench init "$PROJECT_NAME" --frappe-branch version-15 --python python3
cd "$PROJECT_DIR"

write_info "Fixing browserslist warnings..."
npx --yes update-browserslist-db@latest

STEP_END=$(date +%s)
write_step "Bench initialized" "$(( (STEP_END - STEP_START) / 60 ))m $(( (STEP_END - STEP_START) % 60 ))s"

# --- 8. Create Site & Build ---
STEP_START=$(date +%s)
write_info "Creating default site: site1.local..."

# Create the site using the MariaDB root password we set earlier
bench new-site site1.local --admin-password admin --mariadb-root-password frappe

write_info "Setting default site..."
bench use site1.local

write_info "Building assets..."
bench build

STEP_END=$(date +%s)
write_step "Site created and assets built" "$(( (STEP_END - STEP_START) / 60 ))m $(( (STEP_END - STEP_START) % 60 ))s"

# --- Final Summary ---
TOTAL_TIME=$(get_timestamp)
echo ""
write_ok "🎉 Native Linux Setup completed successfully!"
write_ok "Total Execution Time: $TOTAL_TIME"
echo ""
echo -e "\033[0;36mNext Steps:\033[0m"
echo "1. Enter your project folder:"
echo "   cd $PROJECT_DIR"
echo "2. Start the Frappe development server:"
echo "   bench start"
echo "3. Open your browser at http://localhost:8000"
echo "   User: Administrator | Password: admin"