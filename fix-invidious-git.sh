#!/bin/bash

# Quick Fix: Bereinige Invidious-Verzeichnis und repariere Git-Tag
echo "🧹 Bereinige Invidious-Installation..."

# Stoppe Services (falls aktiv)
systemctl stop invidious 2>/dev/null || true
systemctl stop youtube-pepp 2>/dev/null || true

# Entferne und erstelle Invidious-Verzeichnis neu
rm -rf /opt/invidious
mkdir -p /opt/invidious

# Gehe ins Verzeichnis und klone neu
cd /opt/invidious
git clone https://github.com/iv-org/invidious.git .

# Verwende den neuesten verfügbaren Tag
echo "📌 Aktuelle Tags anzeigen..."
git fetch --tags
LATEST_TAG=$(git describe --tags --abbrev=0)
echo "✅ Verwende neuesten Tag: $LATEST_TAG"
git checkout $LATEST_TAG

echo "✅ Verzeichnis bereinigt und Git-Tag repariert!"
echo "🚀 Führen Sie jetzt das Installationsscript erneut aus:"
echo "   sudo bash youtube-pepp-installer-fixed.sh"