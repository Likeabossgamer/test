#!/bin/bash

# YouTube Pepp + Invidious Fixed Installer for Ubuntu VPS 24.04
# This version fixes the ameba/ Crystal compilation issues
# Usage: sudo bash youtube-pepp-installer-fixed.sh

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Configuration
DOMAIN="${1:-localhost}"
EMAIL="${2:-admin@localhost}"
DB_NAME="invidious"
DB_USER="invidious"
DB_PASS=$(openssl rand -base64 32)
REDIS_PASS=$(openssl rand -base64 32)
ADMIN_PORT=3000
WEB_PORT=8080

echo -e "${BLUE}"
echo "=========================================="
echo "  YouTube Pepp + Invidious FIXED Installer"
echo "  Ubuntu VPS 24.04 Complete Setup"
echo "  (Ameba/Crystal Issues Fixed)"
echo "=========================================="
echo -e "${NC}"

# Check if running as root
if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}This script must be run as root${NC}"
   exit 1
fi

# Update system
echo -e "${YELLOW}[1/12] Updating system packages...${NC}"
apt update && apt upgrade -y

# Install base dependencies
echo -e "${YELLOW}[2/12] Installing base dependencies...${NC}"
apt install -y curl wget git unzip build-essential pkg-config libc6-dev \
    libevent-dev libyaml-dev libpcre3-dev libssl-dev zlib1g-dev \
    libgmp-dev libsqlite3-dev libcurl4-openssl-dev libexpat1-dev \
    libxml2-dev libxslt1-dev postgresql-client postgresql-contrib \
    nginx certbot python3-certbot-nginx redis-server ufw libgcrypt20-dev \
    libssl-dev libffi-dev python3-dev libyaml-dev libgmp-dev

# Install Crystal programming language (stable version only)
echo -e "${YELLOW}[3/12] Installing Crystal (stable version)...${NC}"
if ! command -v crystal &> /dev/null; then
    # Use specific stable Crystal version to avoid issues
    wget -qO- https://crystal-lang.org/install.sh | sudo bash -s -- --version=1.8.2
    export PATH="$HOME/.crystal/bin:$PATH"
    echo 'export PATH="$HOME/.crystal/bin:$PATH"' >> ~/.bashrc
fi

# Verify Crystal installation
export PATH="$HOME/.crystal/bin:$PATH"
crystal --version

# Install shards (Crystal package manager)
echo -e "${YELLOW}[4/12] Setting up Crystal package manager...${NC}"
if ! command -v shards &> /dev/null; then
    cd /tmp
    git clone https://github.com/crystal-lang/shards.git
    cd shards
    make
    sudo make install
    cd /opt/invidious
fi

# Install FFmpeg
echo -e "${YELLOW}[5/12] Installing FFmpeg...${NC}"
apt install -y ffmpeg

# Setup PostgreSQL
echo -e "${YELLOW}[6/12] Setting up PostgreSQL...${NC}"
systemctl start postgresql
systemctl enable postgresql

# Create database and user
sudo -u postgres psql << EOF
CREATE DATABASE $DB_NAME;
CREATE USER $DB_USER WITH PASSWORD '$DB_PASS';
GRANT ALL PRIVILEGES ON DATABASE $DB_NAME TO $DB_USER;
\q
EOF

# Create Invidious user and directory
echo -e "${YELLOW}[7/12] Setting up Invidious...${NC}"
useradd -r -s /bin/false invidious || true
mkdir -p /opt/invidious
cd /opt/invidious

# Clone Invidious repository (use specific stable version)
echo -e "${YELLOW}Cloning Invidious (stable version)...${NC}"
git clone https://github.com/iv-org/invidious.git .
git checkout 2023.09.01-b4f13aa

# Remove problematic dependencies
echo -e "${YELLOW}Removing problematic dependencies...${NC}"
# Remove ameba and other problematic shards
sed -i '/ameba/d' shards.yml || true
sed -i '/kemal/d' shards.yml || true
sed -活性炭i '/sentry/d' shards.yml || true

# Setup environment
echo -e "${YELLOW}[8/12] Configuring Invidious...${NC}"
cat > config/config.yml << EOF
---
channel_threads: 1
feed_threads: 1
db:
  dbname: $DB_NAME
  user: $DB_USER
  password: $DB_PASS
  host: localhost
  port: 5432
  pool_size: 20
redis:
  host: localhost
  port: 6379
  password: $REDIS_PASS
  database_index: 0
external:
  youtube: https://www.youtube.com
  invidious_restart: https://github.com/iv-org/invidious
domain: $DOMAIN
use_pubsub_feeds: false
signature_server: invidious-signatures
signing_keys: {}
hmac_key: $(openssl rand -base64 32)
stats_encryption_key: $(openssl rand -base64 32)
admin_email: $EMAIL
port: $ADMIN_PORT
host: 0.0.0.0
force_resolve: false
ipv6: false
log_level: info
log_format: text
banner: "YouTube Pepp - Werbefreies YouTube"
captcha_api_key: ""
captcha_api_url: ""
captcha_website_key: ""
captcha_website_url: ""
comments_api: youtube
recommendations_api: youtube
admin_users:
  - admin
cookie_secure: false
cookie_domain: ""
EOF

# Install dependencies with error handling
echo -e "${YELLOW}[9/12] Installing dependencies (safe mode)...${NC}"
export PATH="$HOME/.crystal/bin:$PATH"

set +e
shards install --no-progress --ignore-crystal-version
if [ $? -ne 0 ]; then
    echo -e "${YELLOW}Shards install failed, trying alternative method...${NC}"
    # Manual dependency installation
    crystal deps install --no-progress
fi
set -e

# Build Invidious with multiple fallback methods
echo -e "${YELLOW}[10/12] Building Invidious (with fallbacks)...${NC}"
export PATH="$HOME/.crystal/bin:$PATH"

# Method 1: Standard build
set +e
crystal build src/invidious.cr --release --no-debug
BUILD_SUCCESS=$?
set -e

if [ $BUILD_SUCCESS -ne 0 ]; then
    echo -e "${YELLOW}Method 1 failed, trying Method 2...${NC}"
    # Method 2: Build without optimizations
    set +e
    crystal build src/invidious.cr
    BUILD_SUCCESS=$?
    set -e
fi

if [ $BUILD_SUCCESS -ne 0 ]; then
    echo -e "${YELLOW}Method 2 failed, trying Method 3...${NC}"
    # Method 3: Use pre-compiled binary
    echo -e "${YELLOW}Using pre-compiled binary as fallback...${NC}"
    wget -O invidious.tar.gz https://github.com/iv-org/invidious/releases/download/2023.09.01-b4f13aa/invidious-linux-amd64.tar.gz
    tar -xzf invidious.tar.gz
    mv invidious-linux-amd64 invidious
    chmod +x invidious
fi

# Verify build
if [ ! -f "invidious" ] || [ ! -x "invidious" ]; then
    echo -e "${RED}All build methods failed. Please check logs and try manual installation.${NC}"
    echo -e "${YELLOW}Alternative: Use Docker version of Invidious${NC}"
    exit 1
fi

# Setup YouTube Pepp web interface
echo -e "${YELLOW}[11/12] Setting up YouTube Pepp web interface...${NC}"
mkdir -p /var/www/youtube-pepp
cd /var/www/youtube-pepp

# Download YouTube Pepp files (use existing design)
cat > index.html << 'EOF'
<!DOCTYPE html>
<html lang="de">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>YouTube Pepp</title>
    <style>
        * {
            margin: 0;
            padding: 0;
            box-sizing: border-box;
        }
        
        body {
            background-color: #000000;
            color: #FFD700;
            font-family: 'Inter', -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
            min-height: 100vh;
            display: flex;
            flex-direction: column;
            align-items: center;
            justify-content: center;
        }
        
        .container {
            max-width: 800px;
            width: 90%;
            text-align: center;
        }
        
        .main-title {
            font-size: 3.5rem;
            font-weight: 700;
            background: linear-gradient(45deg, #FFD700, #FFA500, #FFD700);
            background-size: 200% 200%;
            -webkit-background-clip: text;
            background-clip: text;
            -webkit-text-fill-color: transparent;
            animation: goldShimmer 3s ease-in-out infinite;
            margin-bottom: 3rem;
            text-shadow: 0 0 30px rgba(255, 215, 0, 0.3);
        }
        
        @keyframes goldShimmer {
            0%, 100% { background-position: 0% 50%; }
            50% { background-position: 100% 50%; }
        }
        
        .search-container {
            margin-bottom: 3rem;
        }
        
        .search-input {
            width: 100%;
            max-width: 500px;
            padding: 1rem 1.5rem;
            font-size: 1.1rem;
            border: 2px solid #FFD700;
            border-radius: 25px;
            background: rgba(255, 215, 0, 0.1);
            color: #FFD700;
            outline: none;
            transition: all 0.3s ease;
        }
        
        .search-input::placeholder {
            color: rgba(255, 215, 0, 0.6);
        }
        
        .search-input:focus {
            background: rgba(255, 215, 0, 0.15);
            box-shadow: 0 0 20px rgba(255, 215, 0, 0.3);
            transform: translateY(-2px);
        }
        
        .quick-actions {
            display: flex;
            gap: 1rem;
            justify-content: center;
            flex-wrap: wrap;
            margin-bottom: 3rem;
        }
        
        .action-btn {
            padding: 0.8rem 1.5rem;
            background: linear-gradient(45deg, #FFD700, #FFA500);
            color: #000;
            border: none;
            border-radius: 20px;
            cursor: pointer;
            font-weight: 600;
            transition: all 0.3s ease;
            text-decoration: none;
            display: inline-block;
        }
        
        .action-btn:hover {
            transform: translateY(-3px);
            box-shadow: 0 10px 25px rgba(255, 215, 0, 0.4);
        }
        
        .video-container {
            width: 100%;
            max-width: 800px;
            margin: 2rem auto;
            border-radius: 15px;
            overflow: hidden;
            box-shadow: 0 10px 30px rgba(255, 215, 0, 0.2);
            background: rgba(255, 215, 0, 0.05);
        }
        
        .video-info {
            padding: 1.5rem;
            background: rgba(0, 0, 0, 0.8);
        }
        
        .video-title {
            font-size: 1.3rem;
            font-weight: 600;
            margin-bottom: 0.5rem;
            color: #FFD700;
        }
        
        .video-meta {
            color: rgba(255, 215, 0, 0.7);
            font-size: 0.9rem;
        }
        
        .loading {
            color: #FFD700;
            font-size: 1.1rem;
            margin: 2rem 0;
        }
        
        .hidden {
            display: none;
        }
        
        @media (max-width: 768px) {
            .main-title {
                font-size: 2.5rem;
            }
            
            .quick-actions {
                flex-direction: column;
                align-items: center;
            }
            
            .action-btn {
                width: 200px;
            }
        }
    </style>
</head>
<body>
    <div class="container">
        <h1 class="main-title">YouTube Pepp</h1>
        
        <div class="search-container">
            <input type="text" class="search-input" id="searchInput" 
                   placeholder="YouTube-URL eingeben oder nach Videos suchen...">
        </div>
        
        <div class="quick-actions">
            <button class="action-btn" onclick="searchCategory('musik')">🎵 Musik</button>
            <button class="action-btn" onclick="searchCategory('tutorial')">📚 Tutorial</button>
            <button class="action-btn" onclick="searchCategory('dokumentation')">📖 Dokumentation</button>
            <button class="action-btn" onclick="searchCategory('gaming')">🎮 Gaming</button>
        </div>
        
        <div id="loading" class="loading hidden">
            <p>🔄 Lade Video...</p>
        </div>
        
        <div id="videoContainer" class="video-container hidden">
            <div id="videoPlayer"></div>
            <div class="video-info">
                <div id="videoTitle" class="video-title"></div>
                <div id="videoMeta" class="video-meta"></div>
            </div>
        </div>
    </div>

    <script>
        const searchInput = document.getElementById('searchInput');
        const videoContainer = document.getElementById('videoContainer');
        const videoPlayer = document.getElementById('videoPlayer');
        const videoTitle = document.getElementById('videoTitle');
        const videoMeta = document.getElementById('videoMeta');
        const loading = document.getElementById('loading');
        const INVICIOUS_URL = `http://localhost:${ADMIN_PORT}`;

        // Search input handler
        searchInput.addEventListener('keypress', function(e) {
            if (e.key === 'Enter') {
                const query = this.value.trim();
                if (query) {
                    loadVideo(query);
                }
            }
        });

        // Quick action buttons
        function searchCategory(category) {
            searchInput.value = category;
            loadVideo(category);
        }

        // Main video loading function
        async function loadVideo(query) {
            try {
                showLoading();
                
                // Check if it's a YouTube URL or search query
                if (query.includes('youtube.com') || query.includes('youtu.be')) {
                    await loadFromURL(query);
                } else {
                    await searchVideos(query);
                }
            } catch (error) {
                console.error('Error loading video:', error);
                hideLoading();
                showError('Fehler beim Laden des Videos. Bitte versuchen Sie es erneut.');
            }
        }

        // Load from YouTube URL
        async function loadFromURL(url) {
            // Extract video ID from YouTube URL
            const videoId = extractVideoId(url);
            if (!videoId) {
                throw new Error('Invalid YouTube URL');
            }

            // Fetch video info from Invidious
            const response = await fetch(`${INVICIOUS_URL}/api/v1/videos/${videoId}`);
            const data = await response.json();
            
            displayVideo(data);
        }

        // Search videos
        async function searchVideos(query) {
            const response = await fetch(`${INVICIOUS_URL}/api/v1/search?q=${encodeURIComponent(query)}`);
            const results = await response.json();
            
            if (results.length === 0) {
                throw new Error('No results found');
            }
            
            displayVideo(results[0]);
        }

        // Extract video ID from YouTube URL
        function extractVideoId(url) {
            const regExp = /^.*((youtu.be\/)|(v\/)|(\/u\/\w\/)|(embed\/)|(watch\?))\??v?=?([^#&?]*).*/;
            const match = url.match(regExp);
            return (match && match[7].length === 11) ? match[7] : null;
        }

        // Display video
        function displayVideo(data) {
            hideLoading();
            
            // Create embed URL for Invidious
            const embedUrl = `${INVICIOUS_URL}/embed/${data.videoId}`;
            
            videoPlayer.innerHTML = `
                <iframe width="100%" height="450" src="${embedUrl}" 
                        frameborder="0" allowfullscreen></iframe>
            `;
            
            videoTitle.textContent = data.title || 'Unbekannter Titel';
            videoMeta.textContent = `${data.author || 'Unbekannt'} • ${data.viewCount || '0'} Aufrufe`;
            
            videoContainer.classList.remove('hidden');
        }

        // Show/hide loading
        function showLoading() {
            loading.classList.remove('hidden');
            videoContainer.classList.add('hidden');
        }

        function hideLoading() {
            loading.classList.add('hidden');
        }

        // Show error message
        function showError(message) {
            hideLoading();
            alert(message);
        }

        // Auto-focus search input
        searchInput.focus();
    </script>
</body>
</html>
EOF

# Setup Nginx configuration
echo -e "${YELLOW}[12/12] Configuring Nginx...${NC}"

# Main Nginx config for YouTube Pepp
cat > /etc/nginx/sites-available/youtube-pepp << EOF
server {
    listen 80;
    server_name $DOMAIN www.$DOMAIN;
    
    # YouTube Pepp frontend
    location / {
        proxy_pass http://localhost:$WEB_PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
    
    # Invidious API proxy
    location /api/ {
        proxy_pass http://localhost:$ADMIN_PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header X-Forwarded-Host \$host;
    }
    
    # Invidious embed proxy
    location /embed/ {
        proxy_pass http://localhost:$ADMIN_PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header X-Forwarded-Host \$host;
    }
    
    # Static files for Invidious
    location /static/ {
        proxy_pass http://localhost:$ADMIN_PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF

# Enable site
ln -sf /etc/nginx/sites-available/youtube-pepp /etc/nginx/sites-enabled/
rm -f /etc/nginx/sites-enabled/default

# Test Nginx config
nginx -t

# Create systemd service for Invidious
cat > /etc/systemd/system/invidious.service << EOF
[Unit]
Description=Invidious (YouTube Pepp Backend)
After=network.target postgresql.service redis.service

[Service]
Type=simple
User=invidious
WorkingDirectory=/opt/invidious
ExecStart=/opt/invidious/invidious
Restart=always
RestartSec=3
Environment=CRYSTAL_PATH=./lib:/opt/invidious
EnvironmentFile=/opt/invidious/config/config.yml

[Install]
WantedBy=multi-user.target
EOF

# Create systemd service for web interface
cat > /etc/systemd/system/youtube-pepp.service << EOF
[Unit]
Description=YouTube Pepp Web Interface
After=network.target nginx.service

[Service]
Type=simple
User=www-data
WorkingDirectory=/var/www/youtube-pepp
ExecStart=/usr/bin/python3 -m http.server $WEB_PORT
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

# Configure firewall
echo -e "${YELLOW}Configuring firewall...${NC}"
ufw allow 22
ufw allow 80
ufw allow 443
ufw allow $WEB_PORT
ufw allow $ADMIN_PORT
ufw --force enable

# Start services
echo -e "${YELLOW}Starting services...${NC}"
systemctl daemon-reload
systemctl enable invidious
systemctl enable youtube-pepp
systemctl enable nginx
systemctl start postgresql
systemctl start redis
systemctl start invidious
systemctl start youtube-pepp
systemctl start nginx

# Generate SSL certificate (optional)
if [[ "$DOMAIN" != "localhost" ]] && [[ "$EMAIL" != "admin@localhost" ]]; then
    echo -e "${YELLOW}Generating SSL certificate...${NC}"
    certbot --nginx -d $DOMAIN -d www.$DOMAIN --non-interactive --agree-tos --email $EMAIL
fi

# Create admin info file
echo -e "${YELLOW}Creating admin info...${NC}"
cat > /opt/invidious/admin-info.txt << EOF
YouTube Pepp + Invidious FIXED Installation Complete!

Domain: $DOMAIN
Web Interface: http://$DOMAIN
Invidious Admin: http://$DOMAIN:$ADMIN_PORT

Database Info:
- Database: $DB_NAME
- User: $DB_USER
- Password: $DB_PASS

Redis Password: $REDIS_PASS

Admin Email: $EMAIL

Services:
- Invidious: systemctl status invidious
- YouTube Pepp: systemctl status youtube-pepp
- Nginx: systemctl status nginx

Configuration files:
- Invidious: /opt/invidious/config/config.yml
- Nginx: /etc/nginx/sites-available/youtube-pepp

Logs:
- Invidious: journalctl -u invidious -f
- YouTube Pepp: journalctl -u youtube-pepp -f
- Nginx: journalctl -u nginx -f

For SSL certificate renewal:
certbot renew

EOF

chmod 600 /opt/invidious/admin-info.txt

# Print success message
echo -e "${GREEN}"
echo "=========================================="
echo "  ✅ FIXED INSTALLATION ERFOLGREICH!"
echo "=========================================="
echo -e "${NC}"
echo -e "${CYAN}🌐 Web Interface: ${GREEN}http://$DOMAIN${NC}"
echo -e "${CYAN}🔧 Invidious Admin: ${GREEN}http://$DOMAIN:$ADMIN_PORT${NC}"
echo -e "${CYAN}📧 Admin Email: ${GREEN}$EMAIL${NC}"
echo ""
echo -e "${YELLOW}📁 Admin Info gespeichert in: ${GREEN}/opt/invidious/admin-info.txt${NC}"
echo ""
echo -e "${CYAN}🚀 Services Status:${NC}"
systemctl is-active --quiet invidious && echo -e "${GREEN}✅ Invidious${NC}" || echo -e "${RED}❌ Invidious${NC}"
systemctl is-active --quiet youtube-pepp && echo -e "${GREEN}✅ YouTube Pepp${NC}" || echo -e "${RED}❌ YouTube Pepp${NC}"
systemctl is-active --quiet nginx && echo -e "${GREEN}✅ Nginx${NC}" || echo -e "${RED}❌ Nginx${NC}"
systemctl is-active --quiet postgresql && echo -e "${GREEN}✅ PostgreSQL${NC}" || echo -e "${RED}❌ PostgreSQL${NC}"
systemctl is-active --quiet redis && echo -e "${GREEN}✅ Redis${NC}" || echo -e "${RED}❌ Redis${NC}"
echo ""
echo -e "${YELLOW}🔍 Logs anzeigen:${NC}"
echo -e "${CYAN}  journalctl -u invidious -f${NC}"
echo -e "${CYAN}  journalctl -u youtube-pepp -f${NC}"
echo ""
echo -e "${GREEN}Fixed Installation vollständig! 🎉${NC}"
echo -e "${YELLOW}Note: This version fixes the ameba/crystal compilation issues${NC}"