#!/bin/sh

# Moonraker diagnostic script for Creality K1
# This script helps diagnose common Moonraker issues

# Function to log messages
log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

log "Moonraker Diagnostic Script"
log "=========================="

# Check system information
log "System Information:"
log "  OS: $(uname -a)"
log "  Memory: $(free -m | grep Mem | awk '{print $2 "MB total, " $3 "MB used, " $7 "MB available"}')"
log "  Disk space: $(df -h /usr/data | tail -1 | awk '{print $4 " available on " $1}')"

# Check if Moonraker directory exists
log ""
log "Checking Moonraker installation:"
if [ -d "/usr/data/moonraker" ]; then
    log "  ✓ Moonraker directory exists"
    if [ -f "/usr/data/moonraker/moonraker/moonraker.py" ]; then
        log "  ✓ Moonraker Python file exists"
    else
        log "  ✗ Moonraker Python file missing"
    fi
else
    log "  ✗ Moonraker directory not found"
fi

# Check virtual environment
log ""
log "Checking Python environment:"
if [ -d "/usr/data/moonraker-env" ]; then
    log "  ✓ Virtual environment exists"
    if [ -f "/usr/data/moonraker-env/bin/python" ]; then
        log "  ✓ Virtual environment Python executable exists"
    else
        log "  ✗ Virtual environment Python executable missing"
    fi
else
    log "  ⚠ Virtual environment not found (using system Python)"
fi

# Check Python installation
log ""
log "Checking Python installation:"
if command_exists python3; then
    log "  ✓ Python3 is available: $(python3 --version 2>&1)"
else
    log "  ✗ Python3 not found"
fi

# Check required Python packages
log ""
log "Checking Python dependencies:"
if [ -d "/usr/data/moonraker-env" ]; then
    PYTHON_CMD="/usr/data/moonraker-env/bin/python"
else
    PYTHON_CMD="python3"
fi

for package in tornado pyserial pillow; do
    if $PYTHON_CMD -c "import $package" 2>/dev/null; then
        log "  ✓ $package is available"
    else
        log "  ✗ $package is missing"
    fi
done

# Check if Moonraker is running
log ""
log "Checking Moonraker process:"
if ps | grep -q "moonraker.py"; then
    log "  ✓ Moonraker is running"
    ps | grep moonraker | grep -v grep
else
    log "  ✗ Moonraker is not running"
fi

# Check port 7125
log ""
log "Checking port 7125:"
if netstat -ln 2>/dev/null | grep -q ":7125"; then
    log "  ✓ Port 7125 is in use"
else
    log "  ✗ Port 7125 is not in use"
fi

# Check logs
log ""
log "Checking Moonraker logs:"
if [ -f "/usr/data/printer_data/logs/moonraker.log" ]; then
    log "  ✓ Moonraker log file exists"
    log "  Last 10 lines of log:"
    tail -10 /usr/data/printer_data/logs/moonraker.log | sed 's/^/    /'
else
    log "  ✗ Moonraker log file not found"
fi

# Check configuration
log ""
log "Checking Moonraker configuration:"
if [ -f "/usr/data/printer_data/config/moonraker.conf" ]; then
    log "  ✓ Moonraker configuration exists"
else
    log "  ✗ Moonraker configuration missing"
fi

# Check permissions
log ""
log "Checking permissions:"
if [ -w "/usr/data" ]; then
    log "  ✓ Write access to /usr/data"
else
    log "  ✗ No write access to /usr/data"
fi

if [ -w "/usr/data/printer_data/logs" ]; then
    log "  ✓ Write access to logs directory"
else
    log "  ✗ No write access to logs directory"
fi

log ""
log "Diagnostic complete!"
log "If you see any ✗ marks above, those are the issues that need to be resolved."
