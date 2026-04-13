#!/bin/bash
# A script to package a Swift Package Manager executable into a native macOS .app bundle

# Exit on any error
set -e

APP_NAME="PageIndexMLX"
BUILD_DIR=".build/release"
APP_BUNDLE="${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

echo "🔨 1. Compiling Release build via xcodebuild (Required to compile Apple Metal Shaders)..."
# We MUST use xcodebuild instead of swift build because swift PM ignores compiling .metal shaders!
xcodebuild -scheme PageIndexMLX -configuration Release -destination 'generic/platform=macOS' -derivedDataPath ./.xcodebuild

echo "📁 2. Generating macOS App Bundle Structure..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

echo "📝 3. Generating Info.plist..."
cat > "${CONTENTS_DIR}/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.${APP_NAME}</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
</dict>
</plist>
EOF

echo "⚙️  4. Copying Executable..."
cp "./.xcodebuild/Build/Products/Release/${APP_NAME}" "$MACOS_DIR/"

echo "🧩 5. Extracting and bundling MLX GPU Shaders..."
# xcodebuild places the compiled Metal resources securely inside the DerivedData products folder
find "./.xcodebuild/Build/Products/Release" -name "*.bundle" | while read -r bundle; do
    echo "   -> Found compiled bundle: $(basename "$bundle")"
    cp -R "$bundle" "$RESOURCES_DIR/"
done

echo "🔐 6. Applying Ad-hoc Code Signature for Apple Silicon..."
# Apple Silicon requires all executable code in a bundle to be signed
codesign --force --deep -s - "$APP_BUNDLE"

echo ""
echo "✅ Success! Produced native macOS application instance: ${APP_BUNDLE}"
echo "You can now double click it to launch or move it to your Applications folder."
