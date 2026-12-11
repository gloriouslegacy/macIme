#!/bin/bash
# Xcode 없이 Command Line Tools(swiftc)만으로 MacIme.app 을 만든다.
# 사용: scripts/build.sh [--install]   (--install 이면 /Applications 에 설치)
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/MacIme.app"
VERSION="$(tr -d '[:space:]' < VERSION)"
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

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key><string>com.local.MacIme</string>
	<key>CFBundleName</key><string>MacIme</string>
	<key>CFBundleDisplayName</key><string>MacIme</string>
	<key>CFBundleExecutable</key><string>MacIme</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>$VERSION</string>
	<key>CFBundleVersion</key><string>$VERSION</string>
	<key>LSMinimumSystemVersion</key><string>13.0</string>
	<key>LSUIElement</key><true/>
</dict>
</plist>
EOF

# 자체 서명 인증서가 있으면 그걸로 서명 (재빌드해도 입력 모니터링 권한 유지)
# 없으면 임시(ad-hoc) 서명 → 재빌드할 때마다 권한을 다시 켜야 함
SIGN_ID="${MACIME_SIGN_IDENTITY:-MacIme Self-Signed}"
SIGN_HASH="$(security find-identity -p codesigning 2>/dev/null | awk -v n="\"$SIGN_ID\"" 'index($0, n) {print $2; exit}')"
if [[ -n "$SIGN_HASH" ]]; then
  codesign --force --timestamp=none --sign "$SIGN_HASH" "$APP"
  echo "Signed with: $SIGN_ID"
else
  echo "warning: '$SIGN_ID' 인증서 없음 → ad-hoc 서명 (scripts/create-signing-cert.sh 로 생성 가능)" >&2
  codesign --force --sign - "$APP"
fi
echo "Built $APP (v$VERSION)"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x MacIme 2>/dev/null || true
  rm -rf /Applications/MacIme.app
  ditto "$APP" /Applications/MacIme.app
  echo "Installed to /Applications/MacIme.app"
fi
