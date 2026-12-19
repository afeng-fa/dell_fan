#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Dell 风扇转速控制器"
EXECUTABLE="DellFansController"
VERSION="1.0.2"
ARCH="$(uname -m)"
if [[ "$ARCH" != "arm64" ]]; then
  echo "This release bundles an arm64 ipmitool. Intel Mac builds are not supported by this script." >&2
  exit 1
fi
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
CONTENTS="$APP/Contents"

cd "$ROOT"

export CLANG_MODULE_CACHE_PATH="$ROOT/.build/module-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH"

echo "==> Building Swift release binary ($ARCH)"
SWIFT_ARGS=(
  -c release
  --disable-sandbox
  --cache-path "$ROOT/.build/spm-cache"
  --config-path "$ROOT/.build/spm-config"
  --security-path "$ROOT/.build/spm-security"
  --manifest-cache local
)
swift build "${SWIFT_ARGS[@]}"
BIN_DIR="$(swift build "${SWIFT_ARGS[@]}" --show-bin-path)"
BINARY="$BIN_DIR/$EXECUTABLE"
test -x "$BINARY"

echo "==> Assembling $APP_NAME.app"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources/bin" "$CONTENTS/Resources/lib" "$CONTENTS/Resources/Licenses"

cp "$BINARY" "$CONTENTS/MacOS/$EXECUTABLE"
chmod 755 "$CONTENTS/MacOS/$EXECUTABLE"
cp Resources/Info.plist "$CONTENTS/Info.plist"
plutil -replace CFBundleShortVersionString -string "$VERSION" "$CONTENTS/Info.plist"
plutil -replace CFBundleVersion -string "$VERSION" "$CONTENTS/Info.plist"
cp Resources/AppIcon.icns "$CONTENTS/Resources/AppIcon.icns"
cp Resources/bin/ipmitool "$CONTENTS/Resources/bin/ipmitool"
cp Resources/lib/libcrypto.3.dylib "$CONTENTS/Resources/lib/libcrypto.3.dylib"
chmod 755 "$CONTENTS/Resources/bin/ipmitool"

cp Resources/ipmitool-COPYING "$CONTENTS/Resources/Licenses/ipmitool-COPYING"
cp Resources/OpenSSL-LICENSE.txt "$CONTENTS/Resources/Licenses/OpenSSL-LICENSE.txt"
cp LICENSE "$CONTENTS/Resources/Licenses/LICENSE-APACHE-2.0"
cp NOTICE "$CONTENTS/Resources/Licenses/NOTICE"
printf 'APPL????' > "$CONTENTS/PkgInfo"

xattr -cr "$APP" 2>/dev/null || true

echo "==> Signing (ad-hoc)"
codesign --force --sign - --timestamp=none "$CONTENTS/Resources/lib/libcrypto.3.dylib" >/dev/null
codesign --force --sign - --timestamp=none "$CONTENTS/Resources/bin/ipmitool" >/dev/null
codesign --force --sign - --timestamp=none "$APP" >/dev/null
codesign --verify --strict --verbose=2 "$APP" 2>&1 | tail -2

echo "==> Checking bundled ipmitool"
env -i PATH=/usr/bin:/bin HOME="$ROOT/.home" "$CONTENTS/Resources/bin/ipmitool" -V

echo "==> Creating zip"
mkdir -p "$DIST"
ZIP="$DIST/Dell-风扇转速控制器-${VERSION}-macOS-${ARCH}.zip"
rm -f "$ZIP"
ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"

echo
echo "App:  $APP"
echo "Zip:  $ZIP"
if [[ "${1:-}" == "--open" ]]; then
  open "$APP"
fi
