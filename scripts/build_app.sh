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
# GitHub Release assets only accept ASCII names; the Chinese bundle name is
# preserved inside the archive, not in the archive filename.
ZIP="$DIST/Dell-Fans-Speed-Controller-${VERSION}-macOS-${ARCH}.zip"
rm -f "$ZIP"
# ditto -c -k does not set the UTF-8 filename flag (bit 11), which makes the
# Chinese bundle name come back mangled on Windows and with some unzip builds.
# Python's zipfile always sets that flag for non-ASCII names.
python3 - "$APP" "$ZIP" <<'PY'
import os, sys, zipfile

app, dest = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
    for root, dirs, files in os.walk(app):
        dirs.sort()
        for name in sorted(dirs) + sorted(files):
            path = os.path.join(root, name)
            arcname = os.path.relpath(path, os.path.dirname(app))
            if os.path.islink(path):
                info = zipfile.ZipInfo.from_file(path, arcname)
                info.create_system = 3
                archive.writestr(info, os.readlink(path))
            elif os.path.isdir(path):
                info = zipfile.ZipInfo(arcname + "/")
                info.create_system = 3
                info.external_attr = (0o755 | 0x10) << 16
                archive.writestr(info, b"")
            else:
                archive.write(path, arcname)
PY
test -s "$ZIP"

echo "==> Verifying zip filename encoding"
python3 - "$ZIP" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    missing = [i for i in archive.infolist() if not i.filename.isascii() and not (i.flag_bits & 0x800)]
    if missing:
        raise SystemExit(f"zip: {len(missing)} entry(ies) missing the UTF-8 flag")
    print(f"zip: {len(archive.infolist())} entries, UTF-8 flag present on all non-ASCII names")
PY

echo
echo "App:  $APP"
echo "Zip:  $ZIP"
if [[ "${1:-}" == "--open" ]]; then
  open "$APP"
fi
