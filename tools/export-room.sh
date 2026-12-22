#!/bin/bash
# Nowlight'taki 3D oda modelini Işıklar sekmesinin okuduğu dosyalara aktarır.
# Model kişisel olduğu için depoya ve uygulama paketine girmez; yalnızca bu Mac'te durur.
# Kullanım (proje kökünde):  tools/export-room.sh [Nowlight klasörü]     Nowlight'ta modeli değiştirince yeniden çalıştır.
set -e
cd "$(dirname "$0")/.."
SRC="${1:-../Nowlight}/ios/Nowlight/App"
[ -f "$SRC/RoomScene.swift" ] || { echo "RoomScene.swift bulunamadı: $SRC"; exit 1; }
OUT="$HOME/Library/Application Support/Mate Notch/Room"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp tools/export-room.swift "$TMP/main.swift"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
# Mac Catalyst: model UIKit ile çiziliyor, komut satırı aracı olarak Mac'te derlenir.
swiftc -sdk "$SDK" -target "$(uname -m)-apple-ios17.0-macabi" -Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks" \
  "$SRC/RoomScene.swift" "$SRC/RoomTextures.swift" "$TMP/main.swift" -o "$TMP/export"
mkdir -p "$OUT"
"$TMP/export" "$OUT"
echo "Hazır: $OUT"
