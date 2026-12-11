#!/bin/bash
# Xcode 없이 Command Line Tools(swiftc)만으로 MacIme.app 을 만든다.
# 사용: scripts/build.sh [--install]   (--install 이면 ~/Applications 로 복사)
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/MacIme.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

# Apple Silicon / Intel 모두에서 돌도록 유니버설 바이너리로 만든다
OBJ="build/obj"
mkdir -p "$OBJ"
for arch in arm64 x86_64; do
  swiftc -parse-as-library -O -swift-version 5 \
    -target "$arch-apple-macos13.0" \
    MacIme/*.swift \
    -o "$OBJ/MacIme-$arch"
done
lipo -create "$OBJ/MacIme-arm64" "$OBJ/MacIme-x86_64" -output "$APP/Contents/MacOS/MacIme"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key><string>com.local.MacIme</string>
	<key>CFBundleName</key><string>MacIme</string>
	<key>CFBundleDisplayName</key><string>MacIme</string>
	<key>CFBundleExecutable</key><string>MacIme</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>CFBundleVersion</key><string>1</string>
	<key>LSMinimumSystemVersion</key><string>13.0</string>
	<key>LSUIElement</key><true/>
</dict>
</plist>
EOF

codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications"
  pkill -x MacIme 2>/dev/null || true
  rm -rf "$HOME/Applications/MacIme.app"
  cp -R "$APP" "$HOME/Applications/"
  echo "Installed to ~/Applications/MacIme.app"
fi
