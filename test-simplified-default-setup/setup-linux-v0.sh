#!/bin/bash
# ==============================================================================
# Automated Frappe Framework + Dev Containers Setup (Linux/macOS)
# Version: Final Polish / English Only / Asset Build Fix / Time Tracking
# ==============================================================================

# Stop script on first error
set -e

PROJECT_NAME=${1:-"frappe-dev"}
SCRIPT_DIR=$(pwd)
PROJECT_DIR="$SCRIPT_DIR/$PROJECT_NAME"
IN_PROGRESS_MARKER="$PROJECT_DIR/.setup_in_progress"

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

# --- Cleanup logic (Idempotency) ---
function cleanup() {
    if [ -f "$IN_PROGRESS_MARKER" ]; then
        write_warn "Interruption detected. Cleaning up partial files..."
        rm -rf "$PROJECT_DIR"
        write_ok "Cleanup complete."
    fi
}
trap cleanup EXIT INT TERM

# --- 1. Tool Verification ---
write_info "Checking system tools..."
STEP_START=$(date +%s)

if ! command -v docker &> /dev/null; then
    write_err "Docker is not installed. Please install Docker and docker-compose first."
    exit 1
fi

if ! command -v code &> /dev/null; then
    write_warn "VS Code ('code' command) not found. You will need to open the folder manually later."
else
    write_info "Checking VS Code Dev Container extension..."
    code --install-extension ms-vscode-remote.remote-containers --force > /dev/null 2>&1 || true
fi

STEP_END=$(date +%s)
write_step "Tools verified" "$(( (STEP_END - STEP_START) / 60 ))m $(( (STEP_END - STEP_START) % 60 ))s"

# --- 2. Docker Service Check ---
write_info "Checking Docker service..."
if ! docker info > /dev/null 2>&1; then
    write_err "Docker daemon is not running. Please start Docker and try again."
    exit 1
fi
write_step "Docker service ready"

# --- 3. Project Generation ---
STEP_START=$(date +%s)
write_info "Generating project in: $PROJECT_DIR"

if [ -d "$PROJECT_DIR" ]; then 
    write_warn "Project directory already exists. Stopping existing containers..."
    COMPOSE_FILE="$PROJECT_DIR/docker-compose.yml"
    if [ -f "$COMPOSE_FILE" ]; then
        docker compose -f "$COMPOSE_FILE" down -v --remove-orphans || write_warn "Failed to stop containers gracefully."
    fi
    write_warn "Deleting old project directory..."
    rm -rf "$PROJECT_DIR"
fi

mkdir -p "$PROJECT_DIR/.devcontainer"
mkdir -p "$PROJECT_DIR/.vscode"
touch "$IN_PROGRESS_MARKER"

# --- 4. File Generation ---

# devcontainer.json
cat << 'EOF' > "$PROJECT_DIR/.devcontainer/devcontainer.json"
{
  "name": "Frappe Auto Dev",
  "dockerComposeFile": ["../docker-compose.yml"],
  "service": "frappe",
  "workspaceFolder": "/workspace",
  "customizations": {
    "vscode": {
      "extensions": ["ms-python.python", "frappe.frappe-framework-sdk"],
      "settings": { "python.defaultInterpreterPath": "/usr/bin/python3" }
    }
  },
  "remoteUser": "frappe",
  "postCreateCommand": "bash .devcontainer/bootstrap.sh"
}
EOF

# Dockerfile
cat << 'EOF' > "$PROJECT_DIR/.devcontainer/Dockerfile"
FROM debian:bookworm-slim
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y curl git sudo build-essential python3 python3-venv python3-pip python3-dev mariadb-client redis-server cron wget wkhtmltopdf ca-certificates && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL https://deb.nodesource.com/setup_18.x | bash - && apt-get install -y nodejs && npm install -g yarn
RUN useradd -ms /bin/bash frappe && echo "frappe ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers
USER frappe
RUN pip install --no-cache-dir --break-system-packages frappe-bench
ENV PATH="/home/frappe/.local/bin:${PATH}"
WORKDIR /workspace
CMD ["sleep", "infinity"]
EOF

# docker-compose.yml
cat << 'EOF' > "$PROJECT_DIR/docker-compose.yml"
version: '3.8'
services:
  db:
    image: mariadb:10.6
    environment:
      - MYSQL_ROOT_PASSWORD=frappe
    volumes:
      - mariadb-data:/var/lib/mysql
    networks:
      - frappe-net
  redis-cache:
    image: redis:6-alpine
    networks:
      - frappe-net
  frappe:
    build:
      context: .
      dockerfile: .devcontainer/Dockerfile
    volumes:
      - .:/workspace
    ports:
      - "8000:8000"
      - "9000:9000"
    depends_on:
      - db
      - redis-cache
    networks:
      - frappe-net
networks:
  frappe-net:
    driver: bridge
volumes:
  mariadb-data:
EOF

# bootstrap.sh
cat << 'EOF' > "$PROJECT_DIR/.devcontainer/bootstrap.sh"
#!/bin/bash
LOG_FILE="/workspace/.bootstrap.log"
touch "$LOG_FILE"
START_TIME=$(date +%s)

function log() { echo "[$(date +'%H:%M:%S')] $1" | tee -a "$LOG_FILE"; }

if [ ! -f .frappe_bootstrapped ]; then
    log "Starting installation (5-15 mins)..."
    
    log "Waiting for DB to boot..."
    sleep 5
    
    log "Initializing Bench (Installing Python/Node deps)..."
    if bench init --frappe-branch version-15 bench --skip-assets --python python3 >> "$LOG_FILE" 2>&1; then
        cd bench
        
        log "Updating browserslist database (fixes yarn warnings)..."
        npx --yes update-browserslist-db@latest >> "$LOG_FILE" 2>&1
        
        log "Configuring services (Redis/DB)..."
        bench set-config -g db_host db >> "$LOG_FILE" 2>&1
        bench set-config -g redis_cache redis://redis-cache:6379 >> "$LOG_FILE" 2>&1
        bench set-config -g redis_queue redis://redis-cache:6379 >> "$LOG_FILE" 2>&1
        bench set-config -g redis_socketio redis://redis-cache:6379 >> "$LOG_FILE" 2>&1
        
        log "Creating site1.local and Admin database..."
        bench new-site --admin-password admin --mariadb-root-password frappe --mariadb-user-host-login-scope='%' site1.local >> "$LOG_FILE" 2>&1
        
        log "Finalizing site configuration (Setting default site)..."
        bench use site1.local >> "$LOG_FILE" 2>&1
        bench set-config -g default_site site1.local >> "$LOG_FILE" 2>&1
        
        log "Building assets (Compiling CSS/JS/Icons - Fixes 404s)..."
        bench build >> "$LOG_FILE" 2>&1

        END_TIME=$(date +%s)
        DURATION=$((END_TIME - START_TIME))

        cd ..
        touch .frappe_bootstrapped
        log "SUCCESS: Setup complete in $((DURATION / 60))m $((DURATION % 60))s."
    else
        log "ERROR: Bench init failed. Check .bootstrap.log"
        touch .frappe_failed
        exit 1
    fi
fi
EOF
chmod +x "$PROJECT_DIR/.devcontainer/bootstrap.sh"

# tasks.json
cat << 'EOF' > "$PROJECT_DIR/.vscode/tasks.json"
{
  "version": "2.0.0",
  "tasks": [
    {
      "label": "Start Frappe",
      "type": "shell",
      "command": "until [ -f .frappe_bootstrapped ] || [ -f .frappe_failed ]; do echo 'STILL INSTALLING... Check .bootstrap.log. Waiting 15s...'; sleep 15; done; if [ -f .frappe_failed ]; then echo 'FATAL ERROR. See .bootstrap.log'; exit 1; fi; echo 'Done! Starting server...'; cd bench ; bench start",
      "runOptions": { "runOn": "folderOpen" },
      "presentation": { "reveal": "always", "panel": "new" }
    }
  ]
}
EOF

# README.md
cat << 'EOF' > "$PROJECT_DIR/README.md"
# Frappe Development Environment

## 🚀 Getting Started
1. Access the site: [http://localhost:8000](http://localhost:8000)
2. **Login Credentials**:
   - **User**: `Administrator`
   - **Password**: `admin`

## 🛠 Useful Commands (Inside Container)
- **Start Server**: `cd bench && bench start`
- **Build Assets**: `bench build` (Use if you see 404s for images/css)
- **New App**: `bench new-app <app_name>`
EOF

STEP_END=$(date +%s)
write_step "Project files generated" "$(( (STEP_END - STEP_START) / 60 ))m $(( (STEP_END - STEP_START) % 60 ))s"

# --- 5. Final Launch ---
rm -f "$IN_PROGRESS_MARKER"
trap - EXIT INT TERM # Remove cleanup trap since we succeeded

TOTAL_TIME=$(get_timestamp)
echo ""
write_ok "Setup successful! Total Time: $TOTAL_TIME"

if command -v code &> /dev/null; then
    write_info "Opening project in VS Code..."
    cd "$PROJECT_DIR"
    code .
else
    write_info "Project created successfully at: $PROJECT_DIR"
    write_info "Please open this folder in VS Code and click 'Reopen in Container'."
fi