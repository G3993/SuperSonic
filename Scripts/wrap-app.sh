#!/bin/bash
# Wrap the SoundTemple SwiftPM executable into a proper macOS .app bundle so it
# launches as a foreground GUI application with a window. SwiftPM produces a
# bare CLI binary; macOS treats it as a background tool and won't show its UI.
#
# Usage: ./Scripts/wrap-app.sh [debug|release]
#         then: open SoundTemple.app

set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-debug}"
APP_NAME="SoundTemple"
APP_DIR="${APP_NAME}.app"

echo "Building (${CONFIG})..."
swift build -c "${CONFIG}" --product "${APP_NAME}"

BIN_DIR=".build/arm64-apple-macosx/${CONFIG}"
BIN_PATH="${BIN_DIR}/${APP_NAME}"
if [ ! -f "${BIN_PATH}" ]; then
  echo "Binary not found at ${BIN_PATH}" >&2
  exit 1
fi

echo "Wrapping into ${APP_DIR}..."
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS"
mkdir -p "${APP_DIR}/Contents/Resources"
cp "${BIN_PATH}" "${APP_DIR}/Contents/MacOS/${APP_NAME}"
chmod +x "${APP_DIR}/Contents/MacOS/${APP_NAME}"

cat > "${APP_DIR}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>                  <string>${APP_NAME}</string>
  <key>CFBundleDisplayName</key>           <string>${APP_NAME}</string>
  <key>CFBundleExecutable</key>            <string>${APP_NAME}</string>
  <key>CFBundleIdentifier</key>            <string>dev.soundtemple.${APP_NAME}</string>
  <key>CFBundleVersion</key>               <string>1</string>
  <key>CFBundleShortVersionString</key>    <string>0.1.0</string>
  <key>CFBundlePackageType</key>           <string>APPL</string>
  <key>LSMinimumSystemVersion</key>        <string>14.4</string>
  <key>NSHighResolutionCapable</key>       <true/>
  <key>LSUIElement</key>                   <false/>
  <key>NSPrincipalClass</key>              <string>NSApplication</string>
  <key>NSScreenCaptureUsageDescription</key><string>SoundTemple captures system audio (Spotify, YouTube, Apple Music, browser) and routes it to the 5-zone sound bed.</string>
  <key>NSAudioCaptureUsageDescription</key><string>SoundTemple captures system audio and routes it to the 5-zone sound bed.</string>
  <key>NSMicrophoneUsageDescription</key>  <string>SoundTemple captures system audio output (not your microphone) but macOS shows this prompt for any audio capture path.</string>
</dict>
</plist>
EOF

# --- Code signing ---
# We sign with a STABLE local identity (your self-signed "Easel Dev" cert in
# the login keychain) so macOS TCC remembers our Screen Recording permission
# across rebuilds. Ad-hoc signing (`-`) generates a new code-signature hash
# every build, which causes TCC to forget the grant and re-prompt on every
# launch. With a stable identity, you grant once and it sticks.
#
# Pick the first available code-signing identity by name. Falls back to ad-hoc
# only if no named identity exists.
SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
                  | awk -F'"' '/"[^"]+"/ {print $2; exit}')"

if [ -n "${SIGN_IDENTITY}" ]; then
  echo "Signing as: ${SIGN_IDENTITY}"
  codesign --force --deep --sign "${SIGN_IDENTITY}" \
           --identifier "dev.soundtemple.${APP_NAME}" \
           --timestamp=none \
           --options runtime \
           "${APP_DIR}" >/dev/null 2>&1 || \
  codesign --force --deep --sign "${SIGN_IDENTITY}" \
           --identifier "dev.soundtemple.${APP_NAME}" \
           --timestamp=none \
           "${APP_DIR}"
else
  echo "No code-signing identity found — falling back to ad-hoc (TCC will re-prompt on every rebuild)"
  codesign --force --sign - --timestamp=none "${APP_DIR}"
fi

echo "Wrapped ${APP_DIR}"
echo "Launch with: open ${APP_DIR}"
