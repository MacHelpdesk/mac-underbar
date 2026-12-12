#!/bin/bash
# 只編譯、封裝和簽署 App，不安裝或更動使用者設定。
set -euo pipefail
cd "$(dirname "$0")/.."
name=$(plutil -extract CFBundleName raw Resources/Info.plist)
executable=$(plutil -extract CFBundleExecutable raw Resources/Info.plist)
swift build --configuration release
binary="$(swift build --configuration release --show-bin-path)/$executable"
work=$(mktemp -d "$PWD/.build/bundle.XXXXXX")
trap 'rm -rf "$work"' EXIT

app="$work/$name.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
program="$app/Contents/MacOS/$executable"
cp "$binary" "$program"
# SwiftPM 預設保留連結時的本機物件路徑。只清理封裝副本，保留原始 dSYM。
if codesign -d "$program" >/dev/null 2>&1; then
    codesign --remove-signature "$program"
fi
xcrun strip -S -x "$program"
cp Resources/Info.plist "$app/Contents/Info.plist"
target=$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")
xcrun actool "Resources/$name.icon" --platform macosx --target-device mac \
    --minimum-deployment-target "$target" --compile "$app/Contents/Resources" \
    --app-icon "$name" --output-partial-info-plist "$work/icon.plist" \
    --output-format human-readable-text
/usr/libexec/PlistBuddy -c "Merge '$work/icon.plist'" "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
# 在簽章前擋下除錯資訊中的家目錄。檢查的是二進位內容，包含字串表。
/usr/bin/python3 -I - "$app" <<'PYTHON'
import pathlib, sys
for path in pathlib.Path(sys.argv[1]).rglob("*"):
    if path.is_file() and b"/Users/" in path.read_bytes():
        sys.exit("封裝檔含本機路徑，停止簽章。")
PYTHON
identity="${SIGN_IDENTITY:--}"
timestamp=--timestamp
if [ "$identity" = "-" ]; then timestamp=--timestamp=none; fi
codesign --force --sign "$identity" --options runtime "$timestamp" "$app"
codesign --verify --strict --verbose=2 "$app"

output="$PWD/.build/$name.app"
if [ -e "$output" ]; then
    mv "$output" "$work/previous.app"
fi
mv "$app" "$output"
printf '%s\n' "$output"
