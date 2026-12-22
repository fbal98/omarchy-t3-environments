#!/bin/bash
# Checks launcher edits and the not-running state against temporary files.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
printf '[Desktop Entry]\nName=T3 Code\nExec=t3code --user-data-dir=/x %%U\nType=Application\n' > "$tmp/system.desktop"
export T3_ENV_LAUNCHER=$tmp/apps/t3code.desktop T3_ENV_SYSTEM_LAUNCHER=$tmp/system.desktop T3_ENV_PORT_FILE=$tmp/none
"$here/t3-env" setup | grep -q '"launcherReady":true'
"$here/t3-env" setup >/dev/null
[[ $(grep -c -- 'Exec=t3code --user-data-dir=/x --remote-debugging-port=0 %U' "$T3_ENV_LAUNCHER") == 1 ]]
{ "$here/t3-env" status || true; } | grep -q '"code":"unreachable".*"launcherReady":true'
"$here/t3-env" unsetup >/dev/null
diff "$T3_ENV_LAUNCHER" "$tmp/system.desktop"
rm -r "$tmp/apps" "$tmp/system.desktop"
{ "$here/t3-env" setup || true; } | grep -q '"code":"setup"'
echo ok
