#!/bin/bash
# Read-only guard. Never change the installed bundle or privacy settings.
set -euo pipefail
installed=${1:?installed app path required}
candidate=${2:?candidate app path required}
codesign --verify --strict "$candidate"
if [[ ! -e "$installed" && ! -L "$installed" ]]; then exit 0; fi
codesign --verify --strict "$installed"
requirement=$(codesign -d -r- "$installed" 2>&1 | sed -nE 's/^(# )?designated => (.+)$/\2/p')
if [[ -z "$requirement" ]] || ! codesign --verify --strict -R="$requirement" "$candidate"; then
  echo '签名身份不匹配，已停止更新。请保留已安装的轻译。' >&2
  exit 1
fi
