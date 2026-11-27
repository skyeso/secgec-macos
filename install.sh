#!/bin/bash
# Seçgeç'i derler ve doğrudan /Applications klasörüne kurar.
set -euo pipefail
cd "$(dirname "$0")"

./build.sh

echo "Uygulamalar klasörüne kopyalanıyor..."
killall Secgec 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/com.eso.secgec.plist" 2>/dev/null || true
rm -rf "/Applications/Seçgeç.app"
ditto "build/Seçgeç.app" "/Applications/Seçgeç.app"
rm -rf "build/Seçgeç.app"
xattr -cr "/Applications/Seçgeç.app" 2>/dev/null || true

# Ad-hoc imza değiştiğinde macOS TCC'nin eski cdhash'e takılı kalmasını önler
tccutil reset Accessibility com.eso.secgec 2>/dev/null || true

echo "Kurulum tamamlandı: /Applications/Seçgeç.app"
open "/Applications/Seçgeç.app"
