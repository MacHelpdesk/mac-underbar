#!/bin/bash
# 僅 --notarize 會送出新檔案。--resume 接續已送出的公證，兩者皆不會自行發布。
set -euo pipefail
cd "$(dirname "$0")/.."
case "$#:${1:-}" in
    1:--sign-only|1:--notarize|1:--resume) mode="$1" ;;
    *) echo "用法：scripts/release.sh --sign-only | --notarize | --resume" >&2; exit 64 ;;
esac

name=$(plutil -extract CFBundleName raw Resources/Info.plist)
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
[[ "$name" = Underbar && "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 65
root="$PWD/.release/$version"
app="$root/$name.app"
zip="$name-$version.zip"
record="$root/notary"
if [ "$mode" != --sign-only ]; then
    : "${NOTARY_PROFILE:?請以 NOTARY_PROFILE 指定鑰匙圈中已設定的 Apple 公證設定檔名稱。}"
fi

check_signature() {
    local signature
    codesign --verify --deep --strict --verbose=2 "$1"
    signature=$(codesign --display --verbose=4 "$1" 2>&1)
    if [[ "$signature" != *"Authority=Developer ID Application:"* ||
          "$signature" != *"Timestamp="* || "$signature" != *"(runtime)"* ]]; then
        echo "需要 Developer ID Application 簽章、安全時間戳記和強化執行環境。" >&2
        exit 1
    fi
}

if [ "$mode" != --resume ]; then
    if [ -e "$root/$zip" ] || [ -e "$record/submission.json" ]; then
        echo "這個版本已有發布檔或公證紀錄。若要繼續驗證，請用 --resume。" >&2
        exit 1
    fi
    if [ -z "${SIGN_IDENTITY:-}" ]; then
        identities=$(security find-identity -v -p codesigning |
            awk '/"Developer ID Application:/ {print $2}')
        if ! [[ "$identities" =~ ^[0-9a-fA-F]{40}$ ]]; then
            echo "需要唯一有效的 Developer ID Application 憑證，或以 SIGN_IDENTITY 指定。" >&2
            exit 1
        fi
        SIGN_IDENTITY="$identities"
    fi
    [ "$SIGN_IDENTITY" != "-" ] || { echo "不能用臨時簽章發布。" >&2; exit 1; }
    swift test --configuration release
    SIGN_IDENTITY="$SIGN_IDENTITY" /bin/bash scripts/build-app.sh
    mkdir -p "$record"
    ditto --noextattr ".build/$name.app" "$app"
    check_signature "$app"
    if [ "$mode" = --sign-only ]; then
        echo "已完成簽章，尚未送出公證。"
        exit 0
    fi
    ditto -c -k --keepParent --norsrc "$app" "$record/upload.zip"
    xcrun notarytool submit "$record/upload.zip" --keychain-profile "$NOTARY_PROFILE" \
        --no-wait --output-format json > "$record/pending.json"
    mv "$record/pending.json" "$record/submission.json"
fi

id=$(plutil -extract id raw "$record/submission.json")
echo "等待 Apple 完成公證。"
xcrun notarytool wait "$id" --keychain-profile "$NOTARY_PROFILE" \
    --output-format json > "$record/result.json"
xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" > "$record/log.json"
status=$(plutil -extract status raw "$record/result.json")
if [ "$status" != Accepted ]; then
    echo "公證未通過，請檢查 $record/log.json。" >&2
    exit 1
fi
/usr/bin/python3 -I - "$record/log.json" <<'PYTHON'
import json,sys
with open(sys.argv[1]) as f:
    report = json.load(f)
if report.get("status") != "Accepted" or report.get("issues"):
    sys.exit("Apple 公證紀錄有待確認的項目，請檢查 log.json。")
PYTHON
xcrun stapler staple "$app"
xcrun stapler validate "$app"
# 公證票證附在 App 上。重新封裝並從壓縮檔驗證，確認下載後仍能使用。
stage=$(mktemp -d "$root/verify.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto -c -k --keepParent --norsrc --noextattr "$app" "$stage/$zip"
ditto -x -k "$stage/$zip" "$stage/unpacked"
unpacked="$stage/unpacked/$name.app"
check_signature "$unpacked"
diff -qr "$app" "$unpacked"
xcrun stapler validate "$unpacked"
syspolicy_check distribution "$unpacked"
spctl --assess --type execute --verbose=2 "$unpacked"
if [ -e "$root/$zip" ]; then
    echo "已驗證，保留原有的發布檔。"
    (cd "$root" && shasum -a 256 -c "$zip.sha256")
else
    (cd "$stage" && shasum -a 256 "$zip" > "$zip.sha256")
    mv "$stage/$zip.sha256" "$stage/$zip" "$root/"
    echo "發布檔已完成 $root/$zip"
fi
