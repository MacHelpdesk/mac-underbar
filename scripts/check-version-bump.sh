#!/bin/bash
# 發布內容有異動時，確認 App 版號也有更新。
set -eu
cd "$(dirname "$0")/.."
base="${1:?請指定比較用的 Git 版本}"
manifest=Resources/Info.plist
git rev-parse --verify "$base^{commit}" >/dev/null
if git diff --quiet "$base"...HEAD -- Sources Resources Package.swift; then
    exit 0
fi
if ! git cat-file -e "$base:$manifest" 2>/dev/null; then
    exit 0
fi
old=$(git show "$base:$manifest" | plutil -extract CFBundleShortVersionString raw -)
new=$(plutil -extract CFBundleShortVersionString raw "$manifest")
if [ "$old" = "$new" ]; then
    echo "App 已變更，請更新 $manifest 裡的 CFBundleShortVersionString 及 CHANGELOG.md。" >&2
    exit 1
fi
