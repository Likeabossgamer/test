#!/bin/bash

# FORCE CLEANUP: Bereinige ALLES vollständig
echo "💥 FORCE CLEANUP - Bereinige ALLES..."

# Stoppe ALLE Services
echo "🛑 Stoppe Services..."
systemctl stop invidious youtube-pepp nginx 2>/dev/null || true
systemctl disable invidious youtube-pepp 2>/dev/null || true

# Entferne ALLE Dateien
echo "🧹 Entferne Invidious-Installation..."
rm -rf /opt/invidious
rm -rf /var/www/youtube-pepp

# Entferne User (falls vorhanden)
echo "👤 Entferne invidious User..."
userdel -r invidious 2>/dev/null || true

# Entferne Services
echo "🗑️ Entferne Services..."
rm -f /etc/systemd/system/invidious.service
rm -f /etc/systemd/system/youtube-pepp.service
rm -f /etc/nginx/sites-available/youtube-pepp
rm -f /etc/nginx/sites-enabled/youtube-pepp

# Bereinige Datenbank
echo "💾 Bereinige Datenbank..."
sudo -u postgres dropdb invidious 2>/dev/null || true
sudo -u postgres dropuser invidious 2>/dev/null || true

# Reload systemd
echo "🔄 Reload systemd..."
systemctl daemon-reload

# Erstelle neues Verzeichnis
mkdir -p /opt/invidious
cd /opt/invidious

# Klone Repository
echo "📥 Klone Invidious..."
git clone https://github.com/iv-org/invidious.git .

# Get latest tag
echo "📌 Lade neuesten Tag..."
git fetch --tags
LATEST_TAG=$(git describe --tags --abbrev=0)
echo "✅ Verwende Tag: $LATEST_TAG"
git checkout $LATEST_TAG

echo ""
echo "🎉 FORCE CLEANUP ABGESCHLOSSEN!"
echo "🚀 Jetzt können Sie das Installationsscript sicher ausführen:"
echo "   sudo bash youtube-pepp-installer-fixed.sh ihre-domain.com admin@ihre-domain.com"