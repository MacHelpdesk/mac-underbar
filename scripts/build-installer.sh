#!/bin/bash
# 將已簽章的 Underbar 放進獨立的安裝程式。只封裝，不安裝或上傳。
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/.build/Underbar.app"
if [ "$#" -gt 0 ]; then app="$1"; fi
codesign --verify --strict --deep "$app"
version=$(plutil -extract CFBundleVersion raw Resources/Info.plist)
test "$version" = "$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")"

swift build --configuration release --product UnderbarInstaller
binary="$(swift build --configuration release --show-bin-path)/UnderbarInstaller"
work=$(mktemp -d "$PWD/.build/installer.XXXXXX")
trap 'rm -rf "$work"' EXIT
name="安裝 Underbar"
installer="$work/$name.app"
contents="$installer/Contents"
mkdir -p "$contents/MacOS" "$contents/Helpers" "$contents/Resources"
ditto --noextattr "$app" "$contents/Helpers/Underbar.app"
cp "$app/Contents/Resources/Underbar.icns" "$contents/Resources/Underbar.icns"
program="$contents/MacOS/UnderbarInstaller"
cp "$binary" "$program"
if codesign -d "$program" >/dev/null 2>&1; then
    codesign --remove-signature "$program"
fi
xcrun strip -S -x "$program"

/usr/bin/python3 -I - "$contents" "$name" <<'PYTHON'
import pathlib, plistlib, sys
folder = pathlib.Path(sys.argv[1])
app = plistlib.loads((folder / 'Helpers/Underbar.app/Contents/Info.plist').read_bytes())
fields = ('CFBundleVersion', 'CFBundleShortVersionString', 'LSMinimumSystemVersion',
          'CFBundleDevelopmentRegion', 'CFBundlePackageType', 'CFBundleInfoDictionaryVersion',
          'NSHumanReadableCopyright')
info = {key: app[key] for key in fields}
info.update(CFBundleName=sys.argv[2], CFBundleDisplayName=sys.argv[2],
            CFBundleIdentifier=app['CFBundleIdentifier'] + '.Installer',
            CFBundleExecutable='UnderbarInstaller', CFBundleIconFile='Underbar.icns',
            LSUIElement=True, LSMultipleInstancesProhibited=True, NSPrincipalClass='NSApplication')
(folder / 'Info.plist').write_bytes(plistlib.dumps(info))
for path in folder.rglob('*'):
    if path.is_file() and b"/Users/" in path.read_bytes():
        sys.exit("封裝檔含本機路徑，停止簽章。")
PYTHON
plutil -lint "$contents/Info.plist"
identity="${SIGN_IDENTITY:--}"
timestamp=--timestamp
if [ "$identity" = "-" ]; then timestamp=--timestamp=none; fi
codesign --force --sign "$identity" --options runtime "$timestamp" "$installer"
codesign --verify --strict --deep --verbose=2 "$installer"
diff -qr "$app" "$contents/Helpers/Underbar.app"
output="$PWD/.build/$name.app"
if [ -e "$output" ]; then mv "$output" "$work/previous.app"; fi
mv "$installer" "$output"
printf '%s\n' "$output"
