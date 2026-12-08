#!/bin/sh
# Install nginx.conf from install_mr.sh and restart nginx without
# rerunning the whole install.
# Usage: /opt/bin/curl -fsSL <raw url>/nginx.sh | sh

R=https://raw.githubusercontent.com/carlwhittick/creality-k1-setup/main
T=/usr/data/tmp/install_mr.sh
F=/opt/etc/nginx/nginx.conf

mkdir -p /usr/data/tmp/nginx_body
/opt/bin/curl -fsSL "$R/scripts/install_mr.sh" -o "$T" || exit 1
cp "$F" "$F.bak" 2>/dev/null
sed -n '/cat > \/opt\/etc\/nginx\/nginx.conf/,/^EOF/p' "$T" | sed '1d;$d' > "$F"
rm -f "$T"
if ! /opt/sbin/nginx -t; then
    echo "ERROR: new config invalid, restoring $F.bak"
    cp "$F.bak" "$F"
    exit 1
fi
/opt/sbin/nginx -s reload || /opt/sbin/nginx
echo "nginx updated"
