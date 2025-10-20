#!/usr/bin/env bash
set -euo pipefail

# deploy.sh
# Automated deployment script for Ubuntu/Debian servers.
# What it does:
# - installs Node (LTS), git, build tools
# - installs Caddy (automatic TLS)
# - clones or updates the repo into /opt/jordansmathwork
# - installs npm dependencies
# - creates a systemd service to run the app on PORT (default 8080)
# - configures Caddy to reverse_proxy your domain to localhost:PORT
# - enables a basic UFW firewall (SSH, 80, 443)

# Usage (run as root or with sudo):
#   sudo DOMAIN=ewuhfdwesjn.chickenkiller.com REPO_URL=https://github.com/<you>/<repo>.git ./deploy.sh

# Environment variables you can set:
#  DOMAIN      - required: the domain to obtain TLS for and serve (e.g. ewuhfdwesjn.chickenkiller.com)
#  REPO_URL    - optional: repo URL to clone (default: current workspace assumed)
#  APP_DIR     - optional: install path (default /opt/jordansmathwork)
#  APP_USER    - optional: system user to run the app (default www-data)
#  PORT        - optional: app port (default 8080)

DOMAIN=${DOMAIN:-}
DOMAINS=${DOMAINS:-}
REPO_URL=${REPO_URL:-}
APP_DIR=${APP_DIR:-/opt/jordansmathwork}
APP_USER=${APP_USER:-www-data}
PORT=${PORT:-8080}
NODE_BIN=/usr/bin/node

if [ -z "$DOMAIN" ] && [ -z "$DOMAINS" ]; then
  echo "ERROR: DOMAIN or DOMAINS environment variable must be set."
  echo "Example (single): sudo DOMAIN=ewuhfdwesjn.chickenkiller.com REPO_URL=https://github.com/you/repo.git ./deploy.sh"
  echo "Example (multiple): sudo DOMAINS='a.example.com b.example.com' REPO_URL=... ./deploy.sh"
  exit 1
fi

# Prefer DOMAINS (space-separated) when provided, otherwise use DOMAIN
if [ -n "$DOMAINS" ]; then
  HOSTS="$DOMAINS"
else
  HOSTS="$DOMAIN"
fi

# Check for root
if [ "$(id -u)" -ne 0 ]; then
  echo "This script must be run as root. Re-run with sudo." >&2
  exit 1
fi

echo "Starting deployment for domain: $DOMAIN"

# Update and install base packages
export DEBIAN_FRONTEND=noninteractive
apt update
apt install -y curl gnupg ca-certificates lsb-release software-properties-common git build-essential

# Install Node.js LTS if not present
if ! command -v node >/dev/null 2>&1 || [ ! -x "$NODE_BIN" ]; then
  echo "Installing Node.js LTS"
  curl -fsSL https://deb.nodesource.com/setup_lts.x | bash -
  apt install -y nodejs
else
  echo "Node is already installed: $(node -v)"
fi

# Create app user if it doesn't exist
if ! id -u "$APP_USER" >/dev/null 2>&1; then
  echo "Creating system user $APP_USER"
  useradd --system --no-create-home --shell /usr/sbin/nologin $APP_USER
fi

# Create app dir
mkdir -p "$APP_DIR"
chown "$SUDO_USER":"$SUDO_USER" "$APP_DIR" || true

# Clone or update repository
if [ -n "$REPO_URL" ]; then
  if [ -d "$APP_DIR/.git" ]; then
    echo "Repository already cloned; updating"
    git -C "$APP_DIR" fetch --all
    git -C "$APP_DIR" reset --hard origin/HEAD || true
  else
    echo "Cloning repository $REPO_URL into $APP_DIR"
    rm -rf "$APP_DIR"/*
    git clone "$REPO_URL" "$APP_DIR"
  fi
else
  echo "No REPO_URL provided; assuming current workspace is already on the server path."
fi

# Install npm dependencies
if [ -f "$APP_DIR/package.json" ]; then
  echo "Installing npm dependencies in $APP_DIR"
  cd "$APP_DIR"
  npm ci --only=production || npm install --production
else
  echo "Warning: package.json not found in $APP_DIR. Skipping npm install."
fi

# Create systemd service
SERVICE_FILE=/etc/systemd/system/jordansmathwork.service
cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=JordansMathWork proxy
After=network.target

[Service]
Type=simple
Environment=PORT=$PORT
WorkingDirectory=$APP_DIR
ExecStart=/usr/bin/node $APP_DIR/index.js
Restart=on-failure
User=$APP_USER
Group=$APP_USER
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now jordansmathwork.service

# Install Caddy (official repo) if not installed
if ! command -v caddy >/dev/null 2>&1; then
  echo "Installing Caddy"
  apt install -y debian-keyring debian-archive-keyring apt-transport-https
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | tee /etc/apt/sources.list.d/caddy-stable.list
  apt update
  apt install -y caddy
else
  echo "Caddy already installed: $(caddy version)"
fi

# Write Caddyfile
CADDYFILE=/etc/caddy/Caddyfile
cat > "$CADDYFILE" <<EOF
# Caddy will obtain TLS automatically for the hosts below. Ensure DNS A/CNAME records
# for these hostnames point to this server's public IP before running this script or
# before reloading Caddy so certificate issuance succeeds.
$HOSTS {
  reverse_proxy localhost:$PORT
}
EOF

# Reload Caddy
systemctl reload caddy || systemctl restart caddy

# Configure UFW (optional if UFW not installed it will be installed)
if command -v ufw >/dev/null 2>&1; then
  echo "Configuring UFW"
  ufw allow OpenSSH
  ufw allow 80/tcp
  ufw allow 443/tcp
  ufw --force enable || true
  ufw status verbose
else
  apt install -y ufw
  ufw allow OpenSSH
  ufw allow 80/tcp
  ufw allow 443/tcp
  ufw --force enable || true
  ufw status verbose
fi

echo "Deployment finished."
echo "Visit: https://$DOMAIN/ (Caddy will obtain TLS automatically)"

exit 0
