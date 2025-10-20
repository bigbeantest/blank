Commands to run this project and expose it publicly

This file contains ordered commands and short explanations to run the project locally (Codespaces), deploy to an Ubuntu VPS (systemd + Caddy TLS), and expose a Codespace via a tunnel (cloudflared / ngrok).

---

1) Run in Codespaces (quick test)

# Open the Codespace and in the terminal run:
node index.js

# In the Codespaces UI:
# - Open the Ports panel
# - Find port 8080 and click 'Make Public' (or set visibility to Public)
# - Click "Open in Browser" to get the preview URL (looks like https://8080-<repo>-<id>.githubpreview.dev)

# Verify content:
# Copy the preview URL into your browser. Or from the Codespace terminal run:
curl -v http://127.0.0.1:8080/

Notes:
- Codespaces preview URLs are ephemeral. If you want a stable custom domain, use a tunnel or deploy to a VPS.

---

2) Use cloudflared (Cloudflare Tunnel) from Codespaces (recommended if you want public URL without VPS)

# Install cloudflared (Linux) inside the Codespaces terminal:
wget -q https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64.tgz
tar -xzf cloudflared-linux-amd64.tgz
sudo mv cloudflared /usr/local/bin/cloudflared

# Authenticate (this opens a browser in your local environment; follow Cloudflare instructions):
cloudflared login

# Create a tunnel and run it proxying to local port 8080:
cloudflared tunnel create mytunnel
cloudflared tunnel route dns mytunnel ewuhfdwesjn.chickenkiller.com
cloudflared tunnel run mytunnel --url http://localhost:8080

# Notes:
# - You must have your domain in Cloudflare to route a custom domain through the tunnel.
# - Cloudflare will handle TLS automatically.

---

3) Use ngrok (quick and easy; custom domain requires paid plan)

# Install ngrok (example - use official instructions for your platform):
# After signup, install and authenticate using your authtoken.
ngrok authtoken <YOUR_AUTHTOKEN>
ngrok http 8080

# ngrok prints a public https://...ngrok.io URL which will proxy to your local server.

---

4) Deploy to an Ubuntu VPS (recommended for stable hosting and FreeDNS mapping)

# Connect to VPS (replace VPS_IP and user):
ssh user@VPS_IP

# Update and install prerequisites
sudo apt update && sudo apt upgrade -y
curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash -
sudo apt install -y nodejs build-essential git

# Clone your project
sudo mkdir -p /opt/jordansmathwork
sudo chown $USER:$USER /opt/jordansmathwork
git clone <YOUR_REPO_URL> /opt/jordansmathwork
cd /opt/jordansmathwork
npm ci

# Create a systemd service (run these as root or with sudo):
sudo tee /etc/systemd/system/jordansmathwork.service > /dev/null <<'SERVICE'
[Unit]
Description=JordansMathWork proxy
After=network.target

[Service]
Type=simple
Environment=PORT=8080
WorkingDirectory=/opt/jordansmathwork
ExecStart=/usr/bin/node /opt/jordansmathwork/index.js
Restart=on-failure
User=www-data
Group=www-data
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
SERVICE

# Set ownership and start service
sudo chown -R www-data:www-data /opt/jordansmathwork
sudo systemctl daemon-reload
sudo systemctl enable --now jordansmathwork.service
sudo systemctl status jordansmathwork.service

# Install Caddy (automatic TLS + reverse proxy)
sudo apt install -y debian-keyring debian-archive-keyring apt-transport-https
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | sudo tee /etc/apt/sources.list.d/caddy-stable.list
sudo apt update
sudo apt install -y caddy

# Configure Caddy (edit /etc/caddy/Caddyfile)
sudo tee /etc/caddy/Caddyfile > /dev/null <<'CADDY'
ewuhfdwesjn.chickenkiller.com {
    reverse_proxy localhost:8080
}
CADDY

# Reload Caddy
sudo systemctl reload caddy

# Firewall (UFW)
sudo apt install -y ufw
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw enable
sudo ufw status

# Point FreeDNS A record to your VPS public IP and test:
# Use dig or curl to verify DNS then open the site in your browser.

---

5) Quick troubleshooting commands

# From any client (replace domain):
dig +short ewuhfdwesjn.chickenkiller.com
curl -v http://ewuhfdwesjn.chickenkiller.com/
curl -v http://ewuhfdwesjn.chickenkiller.com:8080/

# On the VPS/local server (check listener and processes):
ss -ltnp | grep node
sudo systemctl status jordansmathwork.service
sudo journalctl -u jordansmathwork.service -f

---

If you'd like, I can add these files to the repo and commit them. I can also create small helper scripts (deploy.sh) to automate the VPS steps.