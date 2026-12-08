#!/bin/sh

# Automated Moonraker/Nginx Installation Script for Creality K1
# Compatible with BusyBox sh shell - FULLY AUTOMATED

# Exit on errors
set -e

# Directories
USR_DATA="/usr/data"
MOONRAKER_DIR="${USR_DATA}/moonraker"
VENV_DIR="${USR_DATA}/moonraker-env"
CONFIG_DIR="${USR_DATA}/printer_data/config"
LOGS_DIR="${USR_DATA}/printer_data/logs"
FLUIDD_DIR="${USR_DATA}/fluidd"
MAINSAIL_DIR="${USR_DATA}/mainsail"
TMPDIR="${USR_DATA}/tmp"
SCRIPT_LOG="${USR_DATA}/moonraker_install.log"

# Create log file
echo "Starting installation script at $(date)" > "${SCRIPT_LOG}"
echo "--------------------------------------------------------------------------" >> "${SCRIPT_LOG}"

# Function to log and print
log() {
    echo "$@" | tee -a "${SCRIPT_LOG}"
}

# Function to create temporary swap file
create_swap_file() {
    log "Creating temporary swap file for additional memory..."
    
    # Check if swap is already active
    if [ -f /proc/swaps ] && grep -q swap /proc/swaps; then
        log "Swap is already active, skipping swap file creation."
        return 0
    fi
    
    # Create 512MB swap file
    SWAP_SIZE="512M"
    SWAP_FILE="/usr/data/install_swap"
    
    log "Creating ${SWAP_SIZE} swap file at ${SWAP_FILE}..."
    dd if=/dev/zero of="${SWAP_FILE}" bs=1M count=512 2>/dev/null || {
        log "Warning: Failed to create swap file, continuing without swap"
        rm -f "${SWAP_FILE}"
        return 1
    }
    
    # Set proper permissions
    chmod 600 "${SWAP_FILE}"
    
    # Create swap
    mkswap "${SWAP_FILE}" || {
        log "Warning: Failed to format swap file, continuing without swap"
        rm -f "${SWAP_FILE}"
        return 1
    }
    
    # Activate swap
    swapon "${SWAP_FILE}" || {
        log "Warning: Failed to activate swap file, continuing without swap"
        rm -f "${SWAP_FILE}"
        return 1
    }
    
    log "Swap file created and activated successfully."
    return 0
}

# Function to remove temporary swap file
remove_swap_file() {
    log "Cleaning up temporary swap file..."
    
    SWAP_FILE="/usr/data/install_swap"
    
    if [ -f "${SWAP_FILE}" ]; then
        # Deactivate swap if active
        if [ -f /proc/swaps ] && grep -q "${SWAP_FILE}" /proc/swaps; then
            swapoff "${SWAP_FILE}" 2>/dev/null || log "Warning: Failed to deactivate swap file"
        fi
        
        # Remove swap file
        rm -f "${SWAP_FILE}" || log "Warning: Failed to remove swap file"
        log "Swap file cleanup completed."
    fi
}

# Create directories
mkdir -p "${TMPDIR}"
mkdir -p "${CONFIG_DIR}"
mkdir -p "${LOGS_DIR}"
mkdir -p "${FLUIDD_DIR}"
mkdir -p "${MAINSAIL_DIR}"

# Set TMPDIR for pip installations
export TMPDIR="${TMPDIR}"
# Keep pip cache off the small root overlay
export PIP_CACHE_DIR=/usr/data/tmp/pip-cache

# Path to Entware
export PATH=$PATH:/opt/bin:/opt/sbin

# Print status message
print_status() {
    log "==========================================================================="
    log "$(date +%H:%M:%S) - $1"
    log "==========================================================================="
}

# Exit on error
exit_on_error() {
    log "ERROR: $1"
    log "Check log at ${SCRIPT_LOG} for details"
    exit 1
}

# Force kill all processes - AGGRESSIVE CLEANUP
force_cleanup() {
    print_status "Performing aggressive cleanup of existing services"

    set +e  # Disable immediate exit on error

    log "Terminating all Moonraker instances..."

    moonraker_pids=$(ps | grep -v grep | grep -E 'moonraker|python.*moonraker' | awk '{print $1}')
    for pid in $moonraker_pids; do
        log "Found process PID $pid, terminating..."
        kill -9 "$pid" 2>/dev/null
    done

    log "Checking python processes for moonraker..."
    for pid in $(ps | grep -v grep | grep python | awk '{print $1}'); do
        cmdline=$(cat /proc/$pid/cmdline 2>/dev/null)
        echo "$cmdline" | grep -q moonraker && {
            log "Found python moonraker PID $pid, terminating..."
            kill -9 "$pid" 2>/dev/null
        }
    done

    log "Terminating all Nginx instances..."
    for pid in $(ps | grep -v grep | grep nginx | awk '{print $1}'); do
        log "Found nginx PID $pid, terminating..."
        kill -9 "$pid" 2>/dev/null
    done

    sleep 2

    killall -9 moonraker 2>/dev/null
    killall -9 nginx 2>/dev/null

    log "Removing temporary files"
    rm -rf "${TMPDIR:?}"/* 2>/dev/null
    rm -rf /root/.cache/pip 2>/dev/null
    mkdir -p "${TMPDIR}"

    rm -f /var/run/moonraker.pid /var/run/nginx.pid 2>/dev/null

    sleep 3

    set -e  # Re-enable exit on error
    log "Cleanup completed"
}

# Install Moonraker
install_moonraker() {
    print_status "Installing Moonraker"
    
    # Check if Moonraker directory exists and remove if necessary
    if [ -d "${MOONRAKER_DIR}" ]; then
        log "Moonraker directory already exists. Deleting..."
        rm -rf "${MOONRAKER_DIR}" || exit_on_error "Failed to delete ${MOONRAKER_DIR}"
    fi
    
    # Create directory and clone repository
    log "Creating Moonraker directory and cloning repository"
    mkdir -p "${MOONRAKER_DIR}" || exit_on_error "Failed to create ${MOONRAKER_DIR}"
    cd "${USR_DATA}" || exit_on_error "Failed to change directory to ${USR_DATA}"
    
    # Clone with --depth=1 to minimize disk usage
    log "Cloning Moonraker repository"
    git clone --depth=1 https://github.com/Arksine/moonraker.git "${MOONRAKER_DIR}" || log "Warning: git clone failed"

    # git on the K1 can exit 0 without checking anything out, so verify
    if [ ! -f "${MOONRAKER_DIR}/moonraker/moonraker.py" ]; then
        log "Clone is incomplete, downloading Moonraker tarball instead"
        rm -rf "${MOONRAKER_DIR}" "${TMPDIR}/moonraker-master" "${TMPDIR}/moonraker.tar.gz"
        # BusyBox wget's TLS is rejected by github.com, so use Entware curl
        if [ ! -x /opt/bin/curl ]; then
            log "Installing curl via Entware"
            /opt/bin/opkg update && /opt/bin/opkg install curl ca-bundle || exit_on_error "Failed to install curl"
        fi
        /opt/bin/curl -fsSL -o "${TMPDIR}/moonraker.tar.gz" https://github.com/Arksine/moonraker/archive/refs/heads/master.tar.gz || exit_on_error "Failed to download Moonraker tarball"
        tar -xzf "${TMPDIR}/moonraker.tar.gz" -C "${TMPDIR}" || exit_on_error "Failed to extract Moonraker tarball"
        mv "${TMPDIR}/moonraker-master" "${MOONRAKER_DIR}" || exit_on_error "Failed to move Moonraker into place"
        rm -f "${TMPDIR}/moonraker.tar.gz"
    fi
    [ -f "${MOONRAKER_DIR}/moonraker/moonraker.py" ] || exit_on_error "Moonraker source missing after download"

    log "Moonraker installed successfully"
    
    # Fix dbus_manager.py to avoid dependency issues
    print_status "Fixing dbus_manager.py to avoid dependency issues"
    cat > "${MOONRAKER_DIR}/moonraker/components/dbus_manager.py" << 'EOF'
# Modified dbus_manager.py for Creality K1
class DbusManager:
    def __init__(self, config):
        self.server = config.get_server()
        self.server.add_log_rollover_item("dbus_manager", None)

def load_component(config):
    return DbusManager(config)
EOF

    log "dbus_manager.py fixed successfully"
}

# Set up Python virtual environment
setup_venv() {
    print_status "Setting up Python virtual environment"
    
    # Remove existing virtual environment if it exists
    if [ -d "${VENV_DIR}" ]; then
        log "Removing existing virtual environment..."
        rm -rf "${VENV_DIR}"
    fi
    
    # Create virtual environment using system packages to save space
    log "Creating virtual environment with system packages..."
    python3 -m venv --system-site-packages "${VENV_DIR}" || {
        log "Failed to create virtual environment with venv module. Creating minimal environment..."
        
        # Create directory structure
        mkdir -p "${VENV_DIR}/bin"
        mkdir -p "${VENV_DIR}/lib/python3.8/site-packages"
        
        # Copy activate script
        cat > "${VENV_DIR}/bin/activate" << 'EOF'
# This file must be used with "source bin/activate" *from bash*
# You cannot run it directly
deactivate () {
    unset -f pydoc >/dev/null 2>&1
    unset -f deactivate
    unset VIRTUAL_ENV
    if [ ! "${1:-}" = "nondestructive" ] ; then
    # Self destruct!
        unset -f deactivate
    fi
}
VIRTUAL_ENV="$VENV_DIR"
export VIRTUAL_ENV
_OLD_VIRTUAL_PATH="$PATH"
PATH="$VIRTUAL_ENV/bin:$PATH"
export PATH
EOF
        
        # Create symlinks to system Python
        ln -sf $(which python3) "${VENV_DIR}/bin/python"
        ln -sf $(which python3) "${VENV_DIR}/bin/python3"
        ln -sf $(which pip3) "${VENV_DIR}/bin/pip"
        ln -sf $(which pip3) "${VENV_DIR}/bin/pip3"
    }
    
    # The K1 has no compiler, so Moonraker's compiled deps (tornado, pillow,
    # streaming-form-data) come from the system site-packages. dbus-fast is
    # not needed because dbus_manager.py is stubbed. Install only the
    # pure-python deps; installing the full requirements file makes pip try
    # to build the compiled ones and roll everything back.
    log "Installing Moonraker pure-python dependencies..."
    "${VENV_DIR}/bin/python" -m pip install --upgrade 'pip<25.1' || log "Warning: Failed to upgrade venv pip"
    "${VENV_DIR}/bin/python" -m pip install --no-cache-dir \
        distro==1.9.0 inotify-simple==2.0.1 libnacl==2.1.0 paho-mqtt==2.1.0 \
        jinja2==3.1.6 ldap3==2.9.1 python-periphery==2.4.1 \
        'importlib_metadata>=6.7,<=9.0' 'apprise>=1.9.3,<=1.13.0' \
        preprocess-cancellation==0.2.1 || exit_on_error "Failed to install Moonraker Python dependencies"
    "${VENV_DIR}/bin/python" -c "import tornado, PIL, streaming_form_data" || exit_on_error "System Python is missing tornado, pillow or streaming_form_data"
    
    log "Python virtual environment set up successfully"
}

# Create Moonraker configuration
create_moonraker_config() {
    print_status "Creating Moonraker configuration"
    
    log "Writing moonraker.conf to ${CONFIG_DIR}/moonraker.conf"
    cat > "${CONFIG_DIR}/moonraker.conf" << 'EOF'
[server]
host: 0.0.0.0
port: 7125
klippy_uds_address: /tmp/klippy_uds
max_upload_size: 1024

[file_manager]
queue_gcode_uploads: False
enable_object_processing: False

[database]
#enable_database_debug: False

[data_store]
temperature_store_size: 600
gcode_store_size: 1000

[machine]
provider: none
validate_service: False
validate_config: False

[authorization]
force_logins: False
cors_domains:
  *.local
  *.lan
  *://app.fluidd.xyz

trusted_clients:
  10.0.0.0/8
  127.0.0.0/8
  169.254.0.0/16
  172.16.0.0/12
  192.168.0.0/16
  FE80::/10
  ::1/128

# enables partial support of Octoprint API
[octoprint_compat]

# enables moonraker to track and store print history.
[history]

[update_manager]
channel: dev
refresh_interval: 168
# buildroot has no system package manager for Moonraker to drive
enable_system_updates: False

[update_manager mainsail]
type: web
channel: stable
repo: mainsail-crew/mainsail
path: /usr/data/mainsail

[update_manager fluidd]
type: web
channel: stable
repo: fluidd-core/fluidd
path: /usr/data/fluidd
EOF

    log "Moonraker configuration created"
}

# Create Nginx configuration with proper structure
create_nginx_config() {
    print_status "Creating Nginx configuration"
    
    # Create Nginx directories
    mkdir -p /opt/etc/nginx /usr/data/tmp/nginx_body
    
    # Remove any existing nginx.conf
    log "Removing any existing nginx.conf"
    rm -f /opt/etc/nginx/nginx.conf
    
    # Use available ports - ports 4408 and 4409, skipping port 80
    log "Creating new nginx.conf (using ports 4408 and 4409)"
    cat > /opt/etc/nginx/nginx.conf << 'EOF'
worker_processes 1;

events {
    worker_connections 1024;
}

http {
    include mime.types;
    default_type application/octet-stream;
    sendfile on;
    keepalive_timeout 65;
    # nginx defaults to 1MB; match Moonraker's max_upload_size so
    # slicers can upload G-code through the UI ports
    client_max_body_size 1024M;
    # /opt sits on the ~97MB root overlay; the access log filled it with
    # webcam snapshot polls, and full disk broke uploads (HTTP 500)
    access_log off;
    # Buffer uploads on /usr/data, not the root overlay
    client_body_temp_path /usr/data/tmp/nginx_body;

    # Serve Fluidd on its own port
    server {
        listen 4408;
        root /usr/data/fluidd;
        
        location / {
            try_files $uri $uri/ /index.html;
        }
        
        location = /index.html {
            add_header Cache-Control "no-store, no-cache, must-revalidate";
        }
        
        location /websocket {
            proxy_pass http://127.0.0.1:7125/websocket;
            proxy_http_version 1.1;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection $connection_upgrade;
            proxy_set_header Host $http_host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        }
        
        location ~ ^/(printer|api|access|machine|server)/ {
            proxy_pass http://127.0.0.1:7125;
            proxy_http_version 1.1;
            proxy_set_header Host $http_host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        }
        
        # Creality's camera server (mjpg-streamer) listens on 8080
        location /webcam/ {
            proxy_pass http://127.0.0.1:8080/;
            proxy_buffering off;
        }
    }
    
    # Serve Mainsail on its own port
    server {
        listen 4409;
        root /usr/data/mainsail;
        
        location / {
            try_files $uri $uri/ /index.html;
        }
        
        location = /index.html {
            add_header Cache-Control "no-store, no-cache, must-revalidate";
        }
        
        location /websocket {
            proxy_pass http://127.0.0.1:7125/websocket;
            proxy_http_version 1.1;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection $connection_upgrade;
            proxy_set_header Host $http_host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        }
        
        location ~ ^/(printer|api|access|machine|server)/ {
            proxy_pass http://127.0.0.1:7125;
            proxy_http_version 1.1;
            proxy_set_header Host $http_host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        }
        
        # Creality's camera server (mjpg-streamer) listens on 8080
        location /webcam/ {
            proxy_pass http://127.0.0.1:8080/;
            proxy_buffering off;
        }
    }
    
    map $http_upgrade $connection_upgrade {
        default upgrade;
        '' close;
    }
}
EOF

    log "Nginx configuration created"
}

# Create Moonraker service startup script
create_moonraker_service() {
    print_status "Creating Moonraker service script"
    
    log "Creating start_moonraker.sh script"
    cat > "${USR_DATA}/start_moonraker.sh" << 'EOF'
#!/bin/sh

# Set up environment
export PATH=$PATH:/opt/bin:/opt/sbin
# Keep pip cache off the small root overlay
export PIP_CACHE_DIR=/usr/data/tmp/pip-cache

# Function to log messages
log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

# Check if Moonraker directory exists
if [ ! -d "/usr/data/moonraker" ]; then
    log "ERROR: Moonraker directory not found at /usr/data/moonraker"
    exit 1
fi

# Check if Moonraker Python file exists
if [ ! -f "/usr/data/moonraker/moonraker/moonraker.py" ]; then
    log "ERROR: Moonraker Python file not found"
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

# Start Moonraker in background with proper logging
nohup $PYTHON_CMD /usr/data/moonraker/moonraker/moonraker.py -d /usr/data/printer_data > /usr/data/printer_data/logs/moonraker.log 2>&1 &
MOONRAKER_PID=$!

# Wait a moment and check if it started
sleep 3

if ps | grep -q "$MOONRAKER_PID"; then
    log "Moonraker started successfully with PID $MOONRAKER_PID"
    echo "Moonraker PID: $MOONRAKER_PID" > /usr/data/printer_data/logs/moonraker.pid
else
    log "ERROR: Moonraker failed to start. Check logs at /usr/data/printer_data/logs/moonraker.log"
    exit 1
fi
EOF

    chmod +x "${USR_DATA}/start_moonraker.sh"
    log "Moonraker service script created at ${USR_DATA}/start_moonraker.sh"
}

# Start Moonraker and Nginx at boot. The name must not contain "moonraker"
# or "nginx": start_moonraker.sh and force_cleanup kill anything matching those.
create_boot_script() {
    print_status "Creating boot script"

    rm -f /etc/init.d/S99moonraker /etc/init.d/S99nginx
    cat > /etc/init.d/S99webui << 'EOF'
#!/bin/sh
# Start Moonraker and Nginx for Mainsail/Fluidd

case "$1" in
    start|restart|"")
        # Entware's /opt can come up late; wait for it
        i=0
        while [ ! -x /opt/sbin/nginx ] && [ $i -lt 30 ]; do
            sleep 1
            i=$((i + 1))
        done
        /usr/data/start_moonraker.sh
        /opt/sbin/nginx -s stop 2>/dev/null
        /opt/sbin/nginx
        ;;
    stop)
        /opt/sbin/nginx -s stop 2>/dev/null
        for pid in $(ps | grep -v grep | grep 'moonraker.py' | awk '{print $1}'); do
            kill "$pid"
        done
        ;;
    *)
        echo "Usage: $0 {start|stop|restart}"
        exit 1
        ;;
esac
EOF

    chmod +x /etc/init.d/S99webui
    log "Boot script created at /etc/init.d/S99webui"
}

# Download a release zip and unpack it into a UI directory
install_ui_release() {
    name="$1"; url="$2"; dest="$3"
    log "Installing ${name} UI..."
    rm -rf "${dest:?}"/*
    mkdir -p "${dest}"
    if /opt/bin/curl -fsSL -o "${TMPDIR}/${name}.zip" "${url}" && unzip -oq "${TMPDIR}/${name}.zip" -d "${dest}"; then
        log "${name} UI files installed successfully"
    else
        log "Failed to download ${name}, creating placeholder"
        echo "<!DOCTYPE html><html><head><title>${name} not installed</title></head><body><h1>${name} UI not installed</h1><p>Download failed. Please check your internet connection.</p></body></html>" > "${dest}/index.html"
    fi
    rm -f "${TMPDIR}/${name}.zip"
}

# Install UI files from prebuilt release zips (the git repos are unbuilt source)
install_ui_files() {
    print_status "Installing UI files"

    # BusyBox wget's TLS is rejected by github.com, so use Entware curl
    [ -x /opt/bin/curl ] || /opt/bin/opkg install curl ca-bundle || exit_on_error "Failed to install curl"
    command -v unzip >/dev/null || /opt/bin/opkg install unzip || exit_on_error "Failed to install unzip"

    install_ui_release Mainsail https://github.com/mainsail-crew/mainsail/releases/latest/download/mainsail.zip "${MAINSAIL_DIR}"
    install_ui_release Fluidd https://github.com/fluidd-core/fluidd/releases/latest/download/fluidd.zip "${FLUIDD_DIR}"
}

# Start Moonraker
start_moonraker() {
    print_status "Starting Moonraker"
    
    log "${USR_DATA}/start_moonraker.sh"
    "${USR_DATA}/start_moonraker.sh"
    
    # Check if Moonraker started
    sleep 2
    if ps | grep python | grep moonraker | grep -v grep >/dev/null; then
        log "Moonraker started successfully!"
    else
        log "Warning: Moonraker may not have started properly. Check logs at ${LOGS_DIR}/moonraker.log"
    fi
}

# Install and start Nginx
start_nginx() {
    print_status "Installing and starting Nginx"
    
    # Check if Nginx is installed
    if [ ! -f "/opt/sbin/nginx" ]; then
        log "Nginx not found, installing via Entware..."
        opkg install nginx || {
            log "ERROR: Failed to install Nginx via Entware"
            log "Please ensure Entware is properly installed and try again"
            return 1
        }
        log "Nginx installed successfully"
    else
        log "Nginx already installed"
    fi
    
    # Check if Nginx configuration exists
    if [ ! -f "/opt/etc/nginx/nginx.conf" ]; then
        log "ERROR: Nginx configuration not found at /opt/etc/nginx/nginx.conf"
        log "Please run the installation script to create the configuration"
        return 1
    fi
    
    # Test Nginx configuration
    log "Testing Nginx configuration..."
    /opt/sbin/nginx -t || {
        log "ERROR: Nginx configuration test failed"
        return 1
    }
    
    # Start Nginx
    log "Starting Nginx..."
    /opt/sbin/nginx || {
        log "ERROR: Failed to start Nginx"
        return 1
    }
    
    # Check if Nginx started
    sleep 2
    if ps | grep nginx | grep -v grep >/dev/null; then
        log "Nginx started successfully!"
        log "Nginx is running on ports 4408 (Fluidd) and 4409 (Mainsail)"
    else
        log "ERROR: Nginx failed to start. Check logs for details."
        return 1
    fi
}

# Main execution
main() {
    print_status "Starting automated installation of Moonraker, Nginx, and UI files for Creality K1"
    
    # Create temporary swap file for additional memory
    create_swap_file || true
    
    # Run all installation steps
    force_cleanup
    install_moonraker
    setup_venv
    create_moonraker_config
    create_nginx_config
    create_moonraker_service
    create_boot_script
    install_ui_files
    
    # Start services
    start_moonraker
    start_nginx
    
    print_status "Installation complete!"
    log ""
    log "Moonraker is running on port 7125"
    log "UI interfaces are installed and ready to use:"
    log "  • Fluidd: http://$(ip route get 1 | awk '{print $7;exit}'):4408"
    log "  • Mainsail: http://$(ip route get 1 | awk '{print $7;exit}'):4409"
    log ""
    log "Installation log saved to: ${SCRIPT_LOG}"
    log ""
    log "Enjoy!"
    
    # Clean up temporary swap file
    remove_swap_file
}

# Execute main function
main
