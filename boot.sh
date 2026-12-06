#!/bin/sh
# Install the S99webui boot script from install_mr.sh without
# rerunning the whole install.
# Usage: /opt/bin/curl -fsSL <raw url>/boot.sh | sh

R=https://raw.githubusercontent.com/carlwhittick/creality-k1-setup/main
T=/usr/data/tmp/install_mr.sh
F=/etc/init.d/S99webui

mkdir -p /usr/data/tmp
/opt/bin/curl -fsSL "$R/scripts/install_mr.sh" -o "$T" || exit 1
sed -n '/cat > \/etc\/init.d\/S99webui/,/^EOF/p' "$T" | sed '1d;$d' > "$F" || {
    echo "Failed to write $F (check: df -h /)"
    exit 1
}
rm -f "$T"
chmod +x "$F"
if head -1 "$F" | grep -q '^#!/bin/sh'; then
    echo "Installed $F"
else
    echo "ERROR: $F looks wrong"
    exit 1
fi
