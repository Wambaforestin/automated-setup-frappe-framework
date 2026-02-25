<# 
  Automated Frappe Framework + Dev Containers Setup (Windows)
  Version: Final Polish / English Only / No-BOM / Asset Build Fix / Time Tracking
  
  DESCRIPTION:
  This script automates the creation of a Frappe development environment.
  It handles:
  1. System prerequisite checks (Docker, VS Code, Extensions).
  2. Automatic project directory and configuration file generation.
  3. Environment-specific fixes (Encoding, Line Endings, Port Locks).
  4. Automatic background installation and server startup.
#>

param(
  # The folder name for your project. Defaults to 'frappe-dev'.
  [string]$ProjectName = "frappe-dev"
)

# Force the script to stop immediately if any command encounters an error.
$ErrorActionPreference = "Stop"

# --- Global Stopwatch for Total Time ---
$GlobalStopwatch = [System.Diagnostics.Stopwatch]::StartNew()

# --- Section: Environment Check ---
# Get the current directory where the script is being executed.
$CurrentDir = Get-Location

# When running a script as Administrator, PowerShell often defaults to C:\Windows\System32.
# We check for this and move to the User's Desktop to avoid writing system files.
if ($CurrentDir -like "*System32*") {
    $TargetDir = Join-Path $env:USERPROFILE "Desktop"
    Set-Location $TargetDir
    Write-Host "[!] Detected System32. Switching to Desktop: $TargetDir" -ForegroundColor Yellow
}
$ScriptDir = Get-Location

# --- Section: UI Helpers ---
# Helper functions to print consistent, color-coded status messages to the console.
function Write-Info($m){ Write-Host "[INFO] $m" -ForegroundColor Cyan }
function Write-Ok($m){ Write-Host "[OK] $m" -ForegroundColor Green }
function Write-Warn($m){ Write-Host "[WARN] $m" -ForegroundColor Yellow }
function Write-Err($m){ Write-Host "[ERROR] $m" -ForegroundColor Red }

# --- 1. Admin Rights Check ---
# The script needs admin rights to install tools via winget and manage Docker Desktop.
$currentPrincipal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Write-Warn "Restarting script with Administrator privileges..."
  # Re-run the current script file with the 'RunAs' verb to trigger the UAC prompt.
  Start-Process powershell "-ExecutionPolicy Bypass -File `"$PSCommandPath`" -ProjectName `"$ProjectName`"" -Verb RunAs
  exit
}

# --- 2. Path Variables ---
# Absolute path to the project folder.
$ProjectDir = Join-Path $ScriptDir $ProjectName
# A hidden file used to track if the setup process is currently active.
$InProgressMarker = Join-Path $ProjectDir ".setup_in_progress"
# A list used to track paths created by this script so they can be cleaned up if an error occurs.
$createdPaths = New-Object System.Collections.ArrayList

# --- 3. Cleanup logic (Idempotency) ---
# This function runs if the script is interrupted (e.g., Ctrl+C).
# It ensures we don't leave a half-finished, broken project folder.
function Cleanup {
  if (Test-Path $InProgressMarker) {
    Write-Warn "Interruption detected. Cleaning up partial files..."
    foreach($path in $createdPaths) {
      if (Test-Path $path) { Remove-Item -Recurse -Force $path -ErrorAction SilentlyContinue }
    }
    Write-Ok "Cleanup complete."
  }
}
# Register the Cleanup function to the engine event for script exit.
Register-EngineEvent PowerShell.Exiting -Action { Cleanup } | Out-Null

# --- 4. Tool Verification ---
Write-Info "Checking system tools..."
$StepTimer = [System.Diagnostics.Stopwatch]::StartNew()

# Use 'winget' (Windows Package Manager) to install Docker if it's missing.
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Info "Docker not found. Installing via winget..."
    winget install -e --id Docker.DockerDesktop --accept-source-agreements --accept-package-agreements
}

# Use 'winget' to install VS Code if it's missing.
if (-not (Get-Command code -ErrorAction SilentlyContinue)) {
    Write-Info "VS Code not found. Installing via winget..."
    winget install -e --id Microsoft.VisualStudioCode --accept-source-agreements
}

# Ensure the 'Dev Containers' extension is installed in VS Code.
Write-Info "Checking VS Code Dev Container extension..."
code --install-extension ms-vscode-remote.remote-containers --force | Out-Null

$StepTimer.Stop()
Write-Ok "Tools verified ($($StepTimer.Elapsed.Minutes)m $($StepTimer.Elapsed.Seconds)s)"

# --- 5. Start Docker Desktop ---
$StepTimer = [System.Diagnostics.Stopwatch]::StartNew()
# Test if the Docker engine is currently running.
try { $null = docker info 2>$null } catch {
    Write-Info "Starting Docker Desktop service..."
    $dockerPath = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    if (Test-Path $dockerPath) {
        # Launch the Docker Desktop UI app.
        Start-Process $dockerPath
        # Loop to wait for the engine to finish booting (Max 2.5 minutes).
        $retry = 0
        while ($retry -lt 30) {
            try { $null = docker info 2>$null; break } catch { $retry++; Start-Sleep -Seconds 5 }
        }
    }
}
$StepTimer.Stop()
Write-Ok "Docker service ready ($($StepTimer.Elapsed.Minutes)m $($StepTimer.Elapsed.Seconds)s)"

# --- 6. Project Generation ---
$StepTimer = [System.Diagnostics.Stopwatch]::StartNew()
Write-Info "Generating project in: $ProjectDir"
if (Test-Path $ProjectDir) { 
    Write-Warn "Project directory already exists. Stopping existing containers to unlock files..."
    $composeFile = Join-Path $ProjectDir "docker-compose.yml"
    
    # IMPORTANT: Windows locks files used by active Docker containers.
    # We must run 'docker compose down' to release these locks before we can delete the folder.
    if (Test-Path $composeFile) {
        try {
            # -v removes volumes, --remove-orphans cleans up old container state.
            docker compose -f $composeFile down -v --remove-orphans
            Write-Ok "Containers stopped and locks released."
        } catch {
            Write-Warn "Could not stop containers gracefully. Deletion might fail if files are locked."
        }
    }
    Write-Warn "Deleting old project directory..."
    Remove-Item -Recurse -Force $ProjectDir 
}

# Create the standard folder structure for the project.
New-Item -ItemType Directory -Path $ProjectDir -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $ProjectDir ".devcontainer") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $ProjectDir ".vscode") -Force | Out-Null
New-Item -ItemType File -Path $InProgressMarker -Force | Out-Null
$createdPaths.Add($ProjectDir) | Out-Null

# --- 7. File Generation ---
# Note: We use -Encoding Ascii for config files because Docker/Linux 
# cannot read the "BOM" (Byte Order Mark) that PowerShell's UTF8 adds.

# Generate devcontainer.json: Defines VS Code container behavior.
$devContainerJson = @'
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
'@
Set-Content -Path "$ProjectDir\.devcontainer\devcontainer.json" -Value $devContainerJson -Encoding Ascii

# Generate Dockerfile: The blueprint for the Linux development environment.
# Note: We include redis-server and cron because the Bench CLI expects them 
# to be available locally during initialization.
$dockerfile = @'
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
'@
Set-Content -Path "$ProjectDir\.devcontainer\Dockerfile" -Value $dockerfile -Encoding Ascii

# Generate docker-compose.yml: Defines the services (Frappe, DB, Redis).
$dockerCompose = @'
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
'@
Set-Content -Path "$ProjectDir\docker-compose.yml" -Value $dockerCompose -Encoding Ascii

# Generate bootstrap.sh: This script runs INSIDE the Linux container.
# It initializes the Bench, creates the site, and builds the assets.
$bootstrap = @'
#!/bin/bash
LOG_FILE="/workspace/.bootstrap.log"
touch "$LOG_FILE"
START_TIME=$(date +%s)

# Log function to provide timestamps for background progress tracking.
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
        # Create a marker file to signal the VS Code task that we are done.
        touch .frappe_bootstrapped
        log "SUCCESS: Setup complete in $((DURATION / 60))m $((DURATION % 60))s."
    else
        log "ERROR: Bench init failed. Check .bootstrap.log"
        touch .frappe_failed
        exit 1
    fi
fi
'@
# CRITICAL FIX: Windows uses CRLF line endings, but Bash (Linux) requires LF.
# We replace Windows line endings with Linux ones before saving.
$bootstrapPath = "$ProjectDir\.devcontainer\bootstrap.sh"
[System.IO.File]::WriteAllText($bootstrapPath, $bootstrap.Replace("`r`n", "`n"))

# Generate tasks.json: Automatic VS Code task to start the server.
$vscodeTask = @'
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
'@
Set-Content -Path "$ProjectDir\.vscode\tasks.json" -Value $vscodeTask -Encoding Ascii

# Generate README.md: Clear instructions for the developer.
$readmeContent = @'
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
'@
Set-Content -Path "$ProjectDir\README.md" -Value $readmeContent -Encoding Ascii

$StepTimer.Stop()
Write-Ok "Project files generated ($($StepTimer.Elapsed.Minutes)m $($StepTimer.Elapsed.Seconds)s)"

# --- 8. Final Launch ---
$GlobalStopwatch.Stop()
$TotalTime = "$($GlobalStopwatch.Elapsed.Minutes)m $($GlobalStopwatch.Elapsed.Seconds)s"

# Remove the setup marker once files are successfully written.
Remove-Item -Force $InProgressMarker
Write-Ok "Setup successful! Total execution time: $TotalTime"
Write-Info "Opening project in VS Code..."
# Set terminal location to the new project and open it in VS Code.
Set-Location $ProjectDir
code .