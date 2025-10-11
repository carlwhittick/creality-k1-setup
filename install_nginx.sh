#!/bin/sh

# Standalone Nginx installation and startup script for Creality K1
# This script installs and configures Nginx for Mainsail and Fluidd

# Set up environment
export PATH=$PATH:/opt/bin:/opt/sbin

# Function to log messages
log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

# Function to exit on error
exit_on_error() {
    log "ERROR: $1"
    exit 1
}

log "Nginx Installation and Setup Script"
log "==================================="

# Check if running as root
if [ "$(id -u)" -ne 0 ]; then
    exit_on_error "This script must be run as root"
fi

# Check if Entware is installed
if [ ! -f "/opt/bin/opkg" ]; then
    exit_on_error "Entware is not installed. Please install Entware first."
fi

# Install Nginx if not already installed
if [ ! -f "/opt/sbin/nginx" ]; then
    log "Installing Nginx via Entware..."
    opkg install nginx || exit_on_error "Failed to install Nginx via Entware"
    log "Nginx installed successfully"
else
    log "Nginx is already installed"
fi

# Create Nginx directories
log "Creating Nginx directories..."
mkdir -p /opt/etc/nginx

# Create Nginx configuration
log "Creating Nginx configuration..."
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
    }
    
    map $http_upgrade $connection_upgrade {
        default upgrade;
        '' close;
    }
}
EOF

# Test Nginx configuration
log "Testing Nginx configuration..."
/opt/sbin/nginx -t || exit_on_error "Nginx configuration test failed"

# Stop any existing Nginx processes
log "Stopping any existing Nginx processes..."
killall nginx 2>/dev/null || true
sleep 2

# Start Nginx
log "Starting Nginx..."
/opt/sbin/nginx || exit_on_error "Failed to start Nginx"

# Check if Nginx started successfully
sleep 2
if ps | grep nginx | grep -v grep >/dev/null; then
    log "Nginx started successfully!"
    log "Web interfaces are now available:"
    log "  • Fluidd: http://$(ip route get 1 | awk '{print $7;exit}'):4408"
    log "  • Mainsail: http://$(ip route get 1 | awk '{print $7;exit}'):4409"
    log ""
    log "Make sure Moonraker is running on port 7125 for full functionality."
else
    exit_on_error "Nginx failed to start. Check the configuration and try again."
fi

log "Nginx installation and setup completed successfully!"
