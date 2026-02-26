<# 
  Automated Frappe Framework + Dev Containers Setup (Windows)
  Version: Frappe v16 / Python 3.14 / English Only / No-BOM
  
  DESCRIPTION:
  This script automates the creation of a Frappe v16 development environment.
  It handles:
  1. System prerequisite checks (Docker, VS Code, Extensions).
  2. Automatic project directory and configuration file generation.
  3. Environment-specific fixes (Encoding, Line Endings, Port Locks).
  4. Automatic background installation and server startup.
#>

param(
  [string]$ProjectName = "frappe-dev-v16"
)

$ErrorActionPreference = "Stop"

# --- Global Stopwatch for Total Time ---
$GlobalStopwatch = [System.Diagnostics.Stopwatch]::StartNew()

# --- Section: Environment Check ---
$CurrentDir = Get-Location

if ($CurrentDir -like "*System32*") {
    $TargetDir = Join-Path $env:USERPROFILE "Desktop"
    Set-Location $TargetDir
    Write-Host "[!] Detected System32. Switching to Desktop: $TargetDir" -ForegroundColor Yellow
}
$ScriptDir = Get-Location

# --- Section: UI Helpers ---
function Get-TimeStamp { return $GlobalStopwatch.Elapsed.ToString("mm'm 'ss's'") }

function Write-Step {
    param($m, $duration = $null)
    $timeStr = ""
    if ($duration) { 
        $timeStr = " ($duration)" 
    }
    Write-Host "[✓] $m$timeStr" -ForegroundColor Green
}

function Write-Info($m){ Write-Host "[INFO] $m" -ForegroundColor Cyan }
function Write-Warn($m){ Write-Host "[WARN] $m" -ForegroundColor Yellow }
function Write-Err($m){ Write-Host "[ERROR] $m" -ForegroundColor Red }

# --- 1. Admin Rights Check ---
$currentPrincipal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Write-Warn "Restarting script with Administrator privileges..."
  Start-Process powershell "-ExecutionPolicy Bypass -File `"$PSCommandPath`" -ProjectName `"$ProjectName`"" -Verb RunAs
  exit
}

# --- 2. Path Variables ---
$ProjectDir = Join-Path $ScriptDir $ProjectName
$InProgressMarker = Join-Path $ProjectDir ".setup_in_progress"
$createdPaths = New-Object System.Collections.ArrayList

# --- 3. Cleanup logic (Idempotency) ---
function Cleanup {
  if (Test-Path $InProgressMarker) {
    Write-Warn "Interruption detected. Cleaning up partial files..."
    foreach($path in $createdPaths) {
      if (Test-Path $path) { Remove-Item -Recurse -Force $path -ErrorAction SilentlyContinue }
    }
    Write-Host "[OK] Cleanup complete." -ForegroundColor Green
  }
}
Register-EngineEvent PowerShell.Exiting -Action { Cleanup } | Out-Null

# --- 4. Tool Verification ---
Write-Info "Checking system tools..."
$StepTimer = [System.Diagnostics.Stopwatch]::StartNew()

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Info "Docker not found. Installing via winget..."
    winget install -e --id Docker.DockerDesktop --accept-source-agreements --accept-package-agreements
}

if (-not (Get-Command code -ErrorAction SilentlyContinue)) {
    Write-Info "VS Code not found. Installing via winget..."
    winget install -e --id Microsoft.VisualStudioCode --accept-source-agreements
}

Write-Info "Checking VS Code Dev Container extension..."
code --install-extension ms-vscode-remote.remote-containers --force | Out-Null

$StepTimer.Stop()
Write-Step "Tools verified" $StepTimer.Elapsed.ToString("mm'm 'ss's'")

# --- 5. Start Docker Desktop ---
$StepTimer = [System.Diagnostics.Stopwatch]::StartNew()
try { $null = docker info 2>$null } catch {
    Write-Info "Starting Docker Desktop service..."
    $dockerPath = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    if (Test-Path $dockerPath) {
        Start-Process $dockerPath
        $retry = 0
        while ($retry -lt 30) {
            try { $null = docker info 2>$null; break } catch { $retry++; Start-Sleep -Seconds 5 }
        }
    }
}
$StepTimer.Stop()
Write-Step "Docker service ready" $StepTimer.Elapsed.ToString("mm'm 'ss's'")

# --- 6. Project Generation ---
$StepTimer = [System.Diagnostics.Stopwatch]::StartNew()
Write-Info "Generating project in: $ProjectDir"

if (Test-Path $ProjectDir) { 
    Write-Warn "Project directory already exists. Stopping existing containers to unlock files..."
    $composeFile = Join-Path $ProjectDir "docker-compose.yml"
    if (Test-Path $composeFile) {
        try {
            docker compose -f $composeFile down -v --remove-orphans
            Write-Host "[OK] Containers stopped and locks released." -ForegroundColor Green
        } catch {
            Write-Warn "Could not stop containers gracefully."
        }
    }
    Write-Warn "Deleting old project directory..."
    Remove-Item -Recurse -Force $ProjectDir 
}

New-Item -ItemType Directory -Path $ProjectDir -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $ProjectDir ".devcontainer") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $ProjectDir ".vscode") -Force | Out-Null
New-Item -ItemType File -Path $InProgressMarker -Force | Out-Null
$createdPaths.Add($ProjectDir) | Out-Null

# --- 7. File Generation (Strictly ASCII arrays to avoid syntax errors) ---

# Generate devcontainer.json
@(
    '{',
    '  "name": "Frappe Auto Dev v16",',
    '  "dockerComposeFile": ["../docker-compose.yml"],',
    '  "service": "frappe",',
    '  "workspaceFolder": "/workspace",',
    '  "customizations": {',
    '    "vscode": {',
    '      "extensions": ["ms-python.python", "frappe.frappe-framework-sdk"],',
    '      "settings": { "python.defaultInterpreterPath": "/usr/local/bin/python3" }',
    '    }',
    '  },',
    '  "remoteUser": "frappe",',
    '  "postCreateCommand": "bash .devcontainer/bootstrap.sh"',
    '}'
) | Set-Content -Path "$ProjectDir\.devcontainer\devcontainer.json" -Encoding Ascii

# Generate Dockerfile (Uses python:3.14-slim for Frappe v16)
@(
    'FROM python:3.14-slim',
    'ENV DEBIAN_FRONTEND=noninteractive',
    'RUN apt-get update && apt-get install -y curl git sudo build-essential mariadb-client libmariadb-dev pkg-config redis-server cron wget wkhtmltopdf ca-certificates && rm -rf /var/lib/apt/lists/*',
    'RUN curl -fsSL https://deb.nodesource.com/setup_20.x | bash - && apt-get install -y nodejs && npm install -g yarn',
    'RUN useradd -ms /bin/bash frappe && echo "frappe ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers',
    'USER frappe',
    'RUN pip install --user --no-cache-dir --break-system-packages frappe-bench',
    'ENV PATH="/home/frappe/.local/bin:${PATH}"',
    'WORKDIR /workspace',
    'CMD ["sleep", "infinity"]'
) | Set-Content -Path "$ProjectDir\.devcontainer\Dockerfile" -Encoding Ascii

# Generate docker-compose.yml
@(
    'version: "3.8"',
    'services:',
    '  db:',
    '    image: mariadb:10.6',
    '    environment:',
    '      - MYSQL_ROOT_PASSWORD=frappe',
    '    volumes:',
    '      - mariadb-data:/var/lib/mysql',
    '    networks:',
    '      - frappe-net',
    '  redis-cache:',
    '    image: redis:6-alpine',
    '    networks:',
    '      - frappe-net',
    '  frappe:',
    '    build:',
    '      context: .',
    '      dockerfile: .devcontainer/Dockerfile',
    '    volumes:',
    '      - .:/workspace',
    '    ports:',
    '      - "8000:8000"',
    '      - "9000:9000"',
    '    depends_on:',
    '      - db',
    '      - redis-cache',
    '    networks:',
    '      - frappe-net',
    'networks:',
    '  frappe-net:',
    '    driver: bridge',
    'volumes:',
    '  mariadb-data:'
) | Set-Content -Path "$ProjectDir\docker-compose.yml" -Encoding Ascii

# Generate bootstrap.sh (Frappe version 16)
@(
    '#!/bin/bash',
    'LOG_FILE="/workspace/.bootstrap.log"',
    'touch "$LOG_FILE"',
    'START_TIME=$(date +%s)',
    '',
    'function log() { echo "[$(date +''%H:%M:%S'')] $1" | tee -a "$LOG_FILE"; }',
    '',
    'if [ ! -f .frappe_bootstrapped ]; then',
    '    log "Starting Frappe v16 installation..."',
    '    sleep 5',
    '    if bench init --frappe-branch version-16 bench --skip-assets --python python3 >> "$LOG_FILE" 2>&1; then',
    '        cd bench',
    '        log "Updating browserslist database..."',
    '        npx --yes update-browserslist-db@latest >> "$LOG_FILE" 2>&1',
    '        log "Configuring bench services..."',
    '        bench set-config -g db_host db >> "$LOG_FILE" 2>&1',
    '        bench set-config -g redis_cache redis://redis-cache:6379 >> "$LOG_FILE" 2>&1',
    '        bench set-config -g redis_queue redis://redis-cache:6379 >> "$LOG_FILE" 2>&1',
    '        bench set-config -g redis_socketio redis://redis-cache:6379 >> "$LOG_FILE" 2>&1',
    '        log "Creating site1.local..."',
    '        bench new-site --admin-password admin --mariadb-root-password frappe --mariadb-user-host-login-scope=''%'' site1.local >> "$LOG_FILE" 2>&1',
    '        log "Setting site1.local as default..."',
    '        bench use site1.local >> "$LOG_FILE" 2>&1',
    '        bench set-config -g default_site site1.local >> "$LOG_FILE" 2>&1',
    '        log "Building assets..."',
    '        bench build >> "$LOG_FILE" 2>&1',
    '        END_TIME=$(date +%s)',
    '        DURATION=$((END_TIME - START_TIME))',
    '        log "SUCCESS: Setup complete in $((DURATION / 60))m $((DURATION % 60))s."',
    '        cd ..',
    '        touch .frappe_bootstrapped',
    '    else',
    '        log "ERROR: Bench init failed. Check .bootstrap.log"',
    '        touch .frappe_failed',
    '        exit 1',
    '    fi',
    'fi'
) | Set-Content -Path "$ProjectDir\.devcontainer\bootstrap.sh" -Encoding Ascii

# CRITICAL FIX: Convert CRLF to LF
$bContent = Get-Content -Path "$ProjectDir\.devcontainer\bootstrap.sh" -Raw
[System.IO.File]::WriteAllText("$ProjectDir\.devcontainer\bootstrap.sh", $bContent.Replace("`r`n", "`n"))

# Generate tasks.json
$taskCommand = "until [ -f .frappe_bootstrapped ] || [ -f .frappe_failed ]; do echo 'STILL INSTALLING... Check .bootstrap.log'; sleep 15; done; if [ -f .frappe_failed ]; then echo 'FATAL ERROR. See .bootstrap.log'; exit 1; fi; echo 'Installation done! Starting server...'; cd bench ; bench start"
@(
    '{',
    '  "version": "2.0.0",',
    '  "tasks": [',
    '    {',
    '      "label": "Start Frappe",',
    '      "type": "shell",',
    '      "command": "' + $taskCommand + '",',
    '      "runOptions": { "runOn": "folderOpen" },',
    '      "presentation": { "reveal": "always", "panel": "new" }',
    '    }',
    '  ]',
    '}'
) | Set-Content -Path "$ProjectDir\.vscode\tasks.json" -Encoding Ascii

# Generate README.md
@(
    '# Frappe v16 Development Environment',
    '',
    '## 🚀 Getting Started',
    '1. Access the site: [http://localhost:8000](http://localhost:8000)',
    '2. **Login Credentials**:',
    '   - **User**: `Administrator`',
    '   - **Password**: `admin`',
    '',
    '## 🛠 Useful Commands (Inside Container)',
    '- **Start Server**: `cd bench && bench start`',
    '- **Build Assets**: `bench build`',
    '- **New App**: `bench new-app <app_name>`'
) | Set-Content -Path "$ProjectDir\README.md" -Encoding Ascii

$StepTimer.Stop()
Write-Step "Project files generated" $StepTimer.Elapsed.ToString("mm'm 'ss's'")

# --- 8. Final Launch ---
$GlobalStopwatch.Stop()
$TotalTime = $GlobalStopwatch.Elapsed.ToString("mm'm 'ss's'")

Remove-Item -Force $InProgressMarker
Write-Host ""
Write-Host "Setup finished! Total Execution Time: $TotalTime" -ForegroundColor Green
Write-Info "Opening VS Code. Remember to click 'Reopen in Container'."
Set-Location $ProjectDir
code .