#!/bin/bash
# 檢查 Git 追蹤的文字檔是否含私人 IPv4 位址或家目錄路徑。
set -u
cd "$(dirname "$0")/.." || exit 2
git rev-parse --is-inside-work-tree >/dev/null || exit 2

PRIVATE_IP='(^|[^0-9.])(10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3}|192\.168\.[0-9]{1,3}\.[0-9]{1,3}|169\.254\.[0-9]{1,3}\.[0-9]{1,3})([^0-9]|$)'
HOME_PATH='/(Users|home)/[A-Za-z0-9._-]+/'

found=0
report() {
  local hits
  hits="$(git grep -n -I -E "$2" -- . ':(exclude)scripts/check-privacy.sh')" || {
    [ "$?" -eq 1 ] || exit 2
  }
  if [ -n "$hits" ]; then
    printf '%s:\n%s\n\n' "$1" "$hits"
    found=1
  fi
}

report "私人 IPv4 位址" "$PRIVATE_IP"
report "家目錄絕對路徑" "$HOME_PATH"

if [ "$found" -eq 0 ]; then
  echo "隱私檢查通過"
else
  echo "請改用 RFC 5737 範例位址或替代文字" >&2
fi
exit "$found"
