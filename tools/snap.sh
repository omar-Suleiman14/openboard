#!/bin/zsh
set -euo pipefail
name=OpenBoard
store_dir=/tmp/$name-snap
shots=/tmp/$name-shots

rm -rf "$store_dir" "$shots"
rm -rf "$HOME/Library/Saved Application State/com.igorsyrbu.openboard.savedState"

APP_STORE="$store_dir/store.sqlite" APP_SEED=1 APP_SNAPSHOT="$shots" \
  "$HOME/Applications/$name.app/Contents/MacOS/$name"
