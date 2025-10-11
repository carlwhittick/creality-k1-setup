#!/bin/sh

# Comprehensive diagnostic script for Creality K1 setup
# This script diagnoses Moonraker, Nginx, and overall system issues

# Function to log messages
log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

log "Comprehensive Creality K1 Diagnostic Script"
log "=========================================="

# Check system information
log "System Information:"
log "  OS: $(uname -a)"
log "  Memory: $(free -m | grep Mem | awk '{print $2 "MB total, " $3 "MB used, " $7 "MB available"}')"
log "  Disk space: $(df -h /usr/data | tail -1 | awk '{print $4 " available on " $1}')"
log "  Uptime: $(uptime)"

# Check Entware installation
log ""
log "Checking Entware installation:"
if [ -d "/opt" ] && [ -f "/opt/bin/opkg" ]; then
    log "  ✓ Entware is installed"
    if command_exists opkg; then
        log "  ✓ opkg command is available"
    else
        log "  ✗ opkg command not found in PATH"
    fi
else
    log "  ✗ Entware is not installed"
    log "  Please install Entware first:"
    log "  wget -O - http://bin.entware.net/mipselsf-k3.4/installer/generic.sh | sh"
fi

# Check Moonraker installation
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

# Check Moonraker process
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

# Check Moonraker logs
log ""
log "Checking Moonraker logs:"
if [ -f "/usr/data/printer_data/logs/moonraker.log" ]; then
    log "  ✓ Moonraker log file exists"
    log "  Last 10 lines of log:"
    tail -10 /usr/data/printer_data/logs/moonraker.log | sed 's/^/    /'
else
    log "  ✗ Moonraker log file not found"
fi

# Check Moonraker configuration
log ""
log "Checking Moonraker configuration:"
if [ -f "/usr/data/printer_data/config/moonraker.conf" ]; then
    log "  ✓ Moonraker configuration exists"
else
    log "  ✗ Moonraker configuration missing"
fi

# Check Nginx installation
log ""
log "Checking Nginx installation:"
if [ -f "/opt/sbin/nginx" ]; then
    log "  ✓ Nginx binary exists"
else
    log "  ✗ Nginx binary not found"
    log "  Install with: opkg install nginx"
fi

# Check Nginx configuration
log ""
log "Checking Nginx configuration:"
if [ -f "/opt/etc/nginx/nginx.conf" ]; then
    log "  ✓ Nginx configuration exists"
else
    log "  ✗ Nginx configuration missing"
fi

# Check Nginx process
log ""
log "Checking Nginx process:"
if ps | grep -q nginx; then
    log "  ✓ Nginx is running"
    ps | grep nginx | grep -v grep
else
    log "  ✗ Nginx is not running"
fi

# Check Nginx ports
log ""
log "Checking Nginx ports:"
for port in 4408 4409; do
    if netstat -ln 2>/dev/null | grep -q ":$port"; then
        log "  ✓ Port $port is in use"
    else
        log "  ✗ Port $port is not in use"
    fi
done

# Check UI files
log ""
log "Checking UI files:"
for ui in fluidd mainsail; do
    if [ -d "/usr/data/$ui" ]; then
        if [ -f "/usr/data/$ui/index.html" ]; then
            log "  ✓ $ui UI files exist"
        else
            log "  ✗ $ui index.html missing"
        fi
    else
        log "  ✗ $ui directory not found"
    fi
done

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

# Check network connectivity
log ""
log "Checking network connectivity:"
if ping -c 1 google.com >/dev/null 2>&1; then
    log "  ✓ Internet connection is working"
else
    log "  ✗ No internet connection"
fi

# Get printer IP address
log ""
log "Printer IP address:"
ip_addr=$(ip route get 1 | awk '{print $7;exit}' 2>/dev/null)
if [ -n "$ip_addr" ]; then
    log "  IP: $ip_addr"
    log "  Web interfaces:"
    log "    • Fluidd: http://$ip_addr:4408"
    log "    • Mainsail: http://$ip_addr:4409"
else
    log "  ✗ Could not determine IP address"
fi

log ""
log "Diagnostic complete!"
log "If you see any ✗ marks above, those are the issues that need to be resolved."
log ""
log "Common solutions:"
log "  • Install missing packages: opkg install <package>"
log "  • Restart services: /usr/data/start_moonraker.sh"
log "  • Check logs: tail -f /usr/data/printer_data/logs/moonraker.log"
log "  • Reinstall: Run the installation script again"
