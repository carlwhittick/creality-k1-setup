#!/bin/sh

# Standalone Moonraker startup script for Creality K1
# This script can be run independently to start Moonraker

# Set up environment
export PATH=$PATH:/opt/bin:/opt/sbin
# Keep pip cache off the small root overlay
export PIP_CACHE_DIR=/usr/data/tmp/pip-cache

# Function to log messages
log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

# Check if running as root or with proper permissions
if [ "$(id -u)" -ne 0 ] && [ ! -w "/usr/data" ]; then
    log "ERROR: This script requires root privileges or write access to /usr/data"
    exit 1
fi

# Check if Moonraker directory exists
if [ ! -d "/usr/data/moonraker" ]; then
    log "ERROR: Moonraker directory not found at /usr/data/moonraker"
    log "Please run the installation script first"
    exit 1
fi

# Check if Moonraker Python file exists
if [ ! -f "/usr/data/moonraker/moonraker/moonraker.py" ]; then
    log "ERROR: Moonraker Python file not found"
    log "Please check your Moonraker installation"
    exit 1
fi

# Check if virtual environment exists
if [ ! -d "/usr/data/moonraker-env" ]; then
    log "WARNING: Virtual environment not found, using system Python"
    PYTHON_CMD="python3"
else
    log "Using virtual environment"
    PYTHON_CMD="/usr/data/moonraker-env/bin/python"
fi

# Create logs directory if it doesn't exist
mkdir -p /usr/data/printer_data/logs

# Kill any existing Moonraker processes (but not this script)
log "Stopping any existing Moonraker processes..."
moonraker_pids=$(ps | grep -v grep | grep -E 'moonraker|python.*moonraker' | awk '{print $1}')
for pid in $moonraker_pids; do
    # Don't kill this script's PID
    if [ "$pid" != "$$" ]; then
        log "Terminating Moonraker process PID $pid"
        kill -9 "$pid" 2>/dev/null
    fi
done

sleep 2

# Start Moonraker with proper error handling
log "Starting Moonraker..."
cd /usr/data/moonraker || {
    log "ERROR: Failed to change to Moonraker directory"
    exit 1
}

# Check if Moonraker is already running
if ps | grep -q "moonraker.py"; then
    log "WARNING: Moonraker appears to already be running"
    log "Use 'killall moonraker' or 'pkill -f moonraker' to stop it first"
    exit 1
fi

# Start Moonraker in background with proper logging
log "Launching Moonraker with command: $PYTHON_CMD /usr/data/moonraker/moonraker/moonraker.py -d /usr/data/printer_data"
nohup $PYTHON_CMD /usr/data/moonraker/moonraker/moonraker.py -d /usr/data/printer_data > /usr/data/printer_data/logs/moonraker.log 2>&1 &
MOONRAKER_PID=$!

# Wait a moment and check if it started
sleep 3

if ps | grep -q "$MOONRAKER_PID"; then
    log "Moonraker started successfully with PID $MOONRAKER_PID"
    echo "Moonraker PID: $MOONRAKER_PID" > /usr/data/printer_data/logs/moonraker.pid
    log "Moonraker is running on port 7125"
    log "Check logs at: /usr/data/printer_data/logs/moonraker.log"
else
    log "ERROR: Moonraker failed to start. Check logs at /usr/data/printer_data/logs/moonraker.log"
    log "Common issues:"
    log "  - Missing Python dependencies"
    log "  - Port 7125 already in use"
    log "  - Permission issues"
    log "  - Invalid configuration"
    exit 1
fi
