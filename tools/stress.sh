#!/bin/zsh
set -euo pipefail
name=OpenBoard
rounds=${1:-20}
actions=${2:-}
source=${3:-}
dir=/tmp/$name-stress
rm -rf "$dir" && mkdir -p "$dir"
if [[ -n $source ]]; then
  cp "$source" "$dir/store.sqlite"
  [[ -f $source-wal ]] && cp "$source-wal" "$dir/store.sqlite-wal"
  seed=0
else
  seed=1
fi
APP_STORE="$dir/store.sqlite" APP_SEED=$seed APP_STRESS=$rounds APP_STRESS_ONLY=$actions \
  "$HOME/Applications/$name.app/Contents/MacOS/$name" 2>&1 | grep --line-buffered STRESS
