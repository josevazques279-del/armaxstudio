#!/usr/bin/env bash
# Builds ArmaxStudio for iOS as an ad-hoc signed sideloadable .ipa.
# Requires macOS with Xcode and xcodegen.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT=$(pwd)
VERSION="${ARMAX_VERSION:-1.0.0}"
BUILD_NUM="${IOS_BUILD_NUMBER:-1}"
BUNDLE_ID="${IOS_BUNDLE_ID:-io.github.josevazques279-del.armaxstudio}"

# Ensure Assets.xcassets has a valid 1024x1024 AppIcon PNG if none was placed yet.
ICON_PATH="$ROOT/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
if [ ! -f "$ICON_PATH" ]; then
    python3 - "$ICON_PATH" <<'PY'
import struct, zlib, sys
w, h = 1024, 1024
raw = bytearray()
for y in range(h):
    raw.append(0)
    for x in range(w):
        # Clean dark slate to cyan gradient with centered geometric cube
        cx, cy = abs(x - 512), abs(y - 512)
        if cx < 240 and cy < 240:
            r, g, b = 26, 178, 240
            if cx < 180 and cy < 180:
                r, g, b = 18, 28, 46
            if cx < 90 and cy < 90:
                r, g, b = 98, 126, 248
        else:
            r = 16 + (x * 16) // w
            g = 20 + (y * 28) // h
            b = 34 + (y * 42) // h
        raw.extend((r, g, b, 255))

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

png = b"\x89PNG\r\n\x1a\n"
png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
png += chunk(b"IDAT", zlib.compress(bytes(raw), 6))
png += chunk(b"IEND", b"")
with open(sys.argv[1], "wb") as f:
    f.write(png)
PY
fi

xcodegen generate --spec "$ROOT/project.yml"

OUT="$ROOT/build"
DERIVED="$OUT/derived"
rm -rf "$DERIVED"
mkdir -p "$OUT"

xcodebuild \
    -project "$ROOT/ArmaxStudio.xcodeproj" \
    -scheme ArmaxStudio \
    -configuration Release \
    -sdk iphoneos \
    -arch arm64 \
    -derivedDataPath "$DERIVED" \
    MARKETING_VERSION="$VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD_NUM" \
    PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    build

BUILT_APP="$DERIVED/Build/Products/Release-iphoneos/ArmaxStudio.app"
test -d "$BUILT_APP"

PAYLOAD_DIR="$OUT/payload_root"
rm -rf "$PAYLOAD_DIR"
mkdir -p "$PAYLOAD_DIR/Payload"
cp -R "$BUILT_APP" "$PAYLOAD_DIR/Payload/ArmaxStudio.app"

# Ad-hoc sign for compatibility with SideStore, AltStore, Sideloadly, Feather, KSign & TrollStore.
codesign --force --sign - "$PAYLOAD_DIR/Payload/ArmaxStudio.app"
codesign --verify --strict "$PAYLOAD_DIR/Payload/ArmaxStudio.app"

IPA="$OUT/ArmaxStudio-$VERSION-ios.ipa"
rm -f "$IPA"
(cd "$PAYLOAD_DIR" && zip -qry "$IPA" Payload)
rm -rf "$PAYLOAD_DIR"
(cd "$OUT" && shasum -a 256 "$(basename "$IPA")" > SHA256SUMS)

echo "Built: $IPA"
cat "$OUT/SHA256SUMS"
