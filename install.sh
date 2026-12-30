#!/bin/bash

# Get latest version
version=$(wget -qO- -t1 -T2 "https://api.github.com/repos/anywherelan/awl/releases/latest" | grep "tag_name" | head -n 1 | awk -F ":" '{print $2}' | sed 's/\"//g;s/,//g;s/ //g')

# Get architecture
architecture=$(uname -m)
case $architecture in
    "arm64" | *aarch64* | *armv8*)
        architecture="arm64"
        ;;
    "armv7l" | "armv6l")
        architecture="arm"
        ;;
    "i386")
        architecture="386"
        ;;
    "x86_64")
        architecture="amd64"
        ;;
    "mips")
        architecture="mips"
        ;;
    "mipsle")
        architecture="mipsle"
        ;;
    *)
        echo "awl doesn't support your architecture"
        exit 1
        ;;
esac

# Check if the script is running as root
if [[ $EUID -ne 0 ]]; then
    echo "Please run this script as root!"
    exit 1
fi

# Let's go! Download the file
tmpdir=$(mktemp -d)
cd "$tmpdir" || exit 1
# NOTE: you need to set the latest release tag and correct arch (x86/arm/etc)
wget https://github.com/anywherelan/awl/releases/download/${version}/awl-linux-${architecture}-${version}.tar.gz
tar xfz awl-linux-${architecture}-${version}.tar.gz

# Keep the config in /etc/anywherelan, but install the binary to /usr/local/bin:
# files under /etc are labeled etc_t, so systemd runs them in the restricted
# init_t domain. install creates a new file, which gives it the bin_t label.
mkdir -p /etc/anywherelan
install -D -o root -g root -m 755 awl /usr/local/bin/awl
cd / && rm -rf "$tmpdir"

# Migrate installs from older versions: the binary used to live in
# /etc/anywherelan and was symlinked from /usr/bin/awl.
rm -f /etc/anywherelan/awl
if [ -L /usr/bin/awl ]; then
    rm -f /usr/bin/awl
fi

# Create systemd file
cat << EOF > /etc/systemd/system/awl.service
[Unit]
Description=Anywherelan server
After=network-online.target nss-lookup.target
Wants=network-online.target nss-lookup.target
ConditionPathExists=/usr/local/bin/awl

[Service]
Type=simple
Environment="AWL_DATA_DIR=/etc/anywherelan"
WorkingDirectory=/etc/anywherelan/
ExecStart=/usr/local/bin/awl
Restart=always
RestartSec=5s
LimitNOFILE=4000

[Install]
WantedBy=multi-user.target
EOF

# Setup systemd unit
systemctl daemon-reload
systemctl enable awl.service
systemctl restart awl.service
systemctl status awl.service

echo "Anywherelan was installed successfully to /usr/local/bin/awl"
