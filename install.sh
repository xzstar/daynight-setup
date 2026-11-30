#!/bin/bash
set -e
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
BASE="$(cd "$(dirname "$0")" && pwd)"
PLIST=/Library/LaunchDaemons/local.daynight.plist

if (( EUID != 0 )); then
  echo "请使用 sudo 运行安装脚本。" >&2
  exit 1
fi

install -d -o root -g wheel -m 755 /Library/PrivilegedHelperTools
install -o root -g wheel -m 755 "$BASE/daynight-power" /Library/PrivilegedHelperTools/local.daynight.power
if [[ ! -e "$PLIST" ]]; then
  pmset -a sleep 5 disksleep 5
fi
install -o root -g wheel -m 644 "$BASE/local.daynight.plist" "$PLIST"
if launchctl print system/local.daynight >/dev/null 2>&1; then
  launchctl bootout system/local.daynight
fi
launchctl enable system/local.daynight
launchctl bootstrap system "$PLIST"
