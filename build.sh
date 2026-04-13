#!/bin/bash
# ============================================================================
#  PageIndex MLX — Build & Package Script
#  Builds both the GUI (.app bundle) and CLI (standalone binary)
# ============================================================================

set -e

# ---- Configuration ----
GUI_NAME="PageIndexMLX"
CLI_NAME="PageIndexCLI"
DERIVED_DATA=".xcodebuild"
BUILD_CONFIG="Release"
PRODUCTS_DIR="${DERIVED_DATA}/Build/Products/${BUILD_CONFIG}"

GUI_APP="${GUI_NAME}.app"
CLI_OUTPUT="dist/${CLI_NAME}"

BOLD="\033[1m"
DIM="\033[2m"
GREEN="\033[32m"
CYAN="\033[36m"
YELLOW="\033[33m"
RED="\033[31m"
RESET="\033[0m"

divider() {
    echo -e "${DIM}$(printf '─%.0s' {1..60})${RESET}"
}

header() {
    echo ""
    divider
    echo -e "${CYAN}${BOLD}  $1${RESET}"
    divider
}

step() {
    echo -e "${GREEN}${BOLD}  ▸${RESET} $1"
}

fail() {
    echo -e "${RED}${BOLD}  ✗ $1${RESET}"
    exit 1
}

# ---- Parse Arguments ----
BUILD_GUI=false
BUILD_CLI=false

if [ $# -eq 0 ]; then
    BUILD_GUI=true
    BUILD_CLI=true
else
    for arg in "$@"; do
        case "$arg" in
            gui|app)   BUILD_GUI=true ;;
            cli)       BUILD_CLI=true ;;
            all)       BUILD_GUI=true; BUILD_CLI=true ;;
            clean)
                step "Cleaning build artifacts..."
                rm -rf "$DERIVED_DATA" dist "$GUI_APP" .swiftpm/xcode/package.xcworkspace/xcshareddata/swiftpm/Package.resolved
                echo -e "${GREEN}  ✓ Clean complete${RESET}"
                exit 0
                ;;
            *)
                echo "Usage: $0 [gui|cli|all|clean]"
                echo "  gui   — Build macOS GUI app bundle only"
                echo "  cli   — Build CLI binary only"
                echo "  all   — Build both (default if no args)"
                echo "  clean — Remove all build artifacts"
                exit 1
                ;;
        esac
    done
fi

header "PageIndex MLX — Build & Package"

step "Resolving package dependencies..."

# Pick any scheme for resolution — deps are shared across all targets
RESOLVE_SCHEME="$GUI_NAME"
$BUILD_CLI && ! $BUILD_GUI && RESOLVE_SCHEME="$CLI_NAME"

# Common xcodebuild flags to work around sandbox restrictions
XCODE_FLAGS=(-derivedDataPath "$DERIVED_DATA" -skipPackagePluginValidation -skipMacroValidation)

RESOLVE_OUTPUT=$(xcodebuild -resolvePackageDependencies -scheme "$RESOLVE_SCHEME" "${XCODE_FLAGS[@]}" 2>&1) || true

if echo "$RESOLVE_OUTPUT" | grep -q "sandbox_apply: Operation not permitted"; then
    echo -e "${YELLOW}  ⚠ Sandbox restriction detected.${RESET}"
    echo -e "${YELLOW}    Your terminal needs Full Disk Access to run xcodebuild.${RESET}"
    echo -e "${YELLOW}    Fix: System Settings → Privacy & Security → Full Disk Access${RESET}"
    echo -e "${YELLOW}    Add your terminal app (Terminal.app, iTerm2, etc.)${RESET}"
    echo ""
    echo -e "${DIM}    Alternatively, build from Xcode directly:${RESET}"
    echo -e "${DIM}    1. Open Package.swift in Xcode${RESET}"
    echo -e "${DIM}    2. Select PageIndexMLX or PageIndexCLI scheme${RESET}"
    echo -e "${DIM}    3. Product → Build (⌘B)${RESET}"
    echo ""
    fail "Sandbox error — grant Full Disk Access to your terminal and retry."
fi

if echo "$RESOLVE_OUTPUT" | grep -q "error:"; then
    echo "$RESOLVE_OUTPUT" | grep "error:"
    fail "Package dependency resolution failed."
fi

echo -e "${GREEN}  ✓ Dependencies resolved${RESET}"

# ============================================================================
#  STEP 1: Compile via xcodebuild
# ============================================================================

SCHEMES_TO_BUILD=()
$BUILD_GUI && SCHEMES_TO_BUILD+=("$GUI_NAME")
$BUILD_CLI && SCHEMES_TO_BUILD+=("$CLI_NAME")

for scheme in "${SCHEMES_TO_BUILD[@]}"; do
    step "Compiling ${scheme} (${BUILD_CONFIG})..."
    
    # Run xcodebuild with full output visible — don't pipe/suppress
    if ! xcodebuild \
        -scheme "$scheme" \
        -configuration "$BUILD_CONFIG" \
        -destination 'generic/platform=macOS' \
        "${XCODE_FLAGS[@]}" \
        build 2>&1 | tee /tmp/pageindex_build_${scheme}.log | grep -E "^(Build |Compil|Link|error:|warning:|✗|SUCCEED|FAIL)" ; then
        
        # Check if build actually succeeded despite grep exit code
        if [ ! -f "${PRODUCTS_DIR}/${scheme}" ]; then
            echo ""
            echo -e "${RED}${BOLD}  Full build log:${RESET}"
            tail -20 /tmp/pageindex_build_${scheme}.log
            echo ""
            fail "Compilation failed for ${scheme}"
        fi
    fi
    
    # Final verification — binary must exist
    if [ ! -f "${PRODUCTS_DIR}/${scheme}" ]; then
        echo ""
        echo -e "${RED}${BOLD}  Build log tail:${RESET}"
        tail -20 /tmp/pageindex_build_${scheme}.log
        echo ""
        fail "Compilation failed — ${scheme} binary not found in ${PRODUCTS_DIR}/"
    fi
    
    echo -e "${GREEN}${BOLD}  ✓ ${scheme} compiled successfully${RESET}"
done

# ============================================================================
#  STEP 2: Package GUI as .app bundle
# ============================================================================

if $BUILD_GUI; then
    header "Packaging GUI → ${GUI_APP}"
    
    step "Creating app bundle structure..."
    rm -rf "$GUI_APP"
    mkdir -p "${GUI_APP}/Contents/MacOS"
    mkdir -p "${GUI_APP}/Contents/Resources"
    
    step "Writing Info.plist..."
    cat > "${GUI_APP}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>${GUI_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.${GUI_NAME}</string>
    <key>CFBundleName</key>
    <string>PageIndex MLX</string>
    <key>CFBundleDisplayName</key>
    <string>PageIndex MLX</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.0</string>
    <key>CFBundleVersion</key>
    <string>$(date +%Y%m%d)</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF
    
    step "Copying executable..."
    cp "${PRODUCTS_DIR}/${GUI_NAME}" "${GUI_APP}/Contents/MacOS/"
    
    step "Bundling MLX GPU shaders..."
    find "${PRODUCTS_DIR}" -name "*.bundle" | while read -r bundle; do
        echo -e "    ${DIM}→ $(basename "$bundle")${RESET}"
        cp -R "$bundle" "${GUI_APP}/Contents/Resources/"
    done
    
    step "Code signing (ad-hoc)..."
    codesign --force --deep -s - "$GUI_APP" 2>/dev/null
    
    APP_SIZE=$(du -sh "$GUI_APP" | awk '{print $1}')
    echo -e "${GREEN}${BOLD}  ✓ GUI app ready: ${GUI_APP} (${APP_SIZE})${RESET}"
fi

# ============================================================================
#  STEP 3: Package CLI as standalone binary
# ============================================================================

if $BUILD_CLI; then
    header "Packaging CLI → ${CLI_OUTPUT}"
    
    step "Creating dist directory..."
    mkdir -p dist
    
    step "Copying CLI binary..."
    cp "${PRODUCTS_DIR}/${CLI_NAME}" "${CLI_OUTPUT}"
    
    step "Code signing (ad-hoc)..."
    codesign --force -s - "${CLI_OUTPUT}" 2>/dev/null
    
    chmod +x "${CLI_OUTPUT}"
    
    CLI_SIZE=$(du -sh "${CLI_OUTPUT}" | awk '{print $1}')
    echo -e "${GREEN}${BOLD}  ✓ CLI binary ready: ${CLI_OUTPUT} (${CLI_SIZE})${RESET}"
fi

# ============================================================================
#  Summary
# ============================================================================

header "Build Complete"

if $BUILD_GUI; then
    echo -e "  ${CYAN}GUI:${RESET}  ./${GUI_APP}"
    echo -e "        ${DIM}Double-click to launch, or move to /Applications${RESET}"
fi

if $BUILD_CLI; then
    echo -e "  ${CYAN}CLI:${RESET}  ./${CLI_OUTPUT}"
    echo -e "        ${DIM}Run directly: ./${CLI_OUTPUT}${RESET}"
    echo -e "        ${DIM}Or install:   cp ${CLI_OUTPUT} /usr/local/bin/${CLI_NAME}${RESET}"
fi

echo ""
