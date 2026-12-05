#!/bin/zsh
set -euo pipefail
here=${0:A:h}
cd "$here"

name=OpenBoard
version=${VERSION:-0.1.0}
config=release
[[ " $* " == *" --debug "* ]] && config=debug
scratch="$HOME/Library/Developer/$name/build"
rust_lib=core/target/release/libopenboard_core

if [[ " $* " == *" --clean "* ]]; then
  [[ -d /opt/homebrew/opt/rustup/bin ]] && path=(/opt/homebrew/opt/rustup/bin $path)
  (cd core && cargo clean --quiet)
  rm -rf "$scratch" dist \
    Sources/OpenBoardCore/OpenBoardCore.swift Sources/OpenBoardCoreFFI/include/OpenBoardCoreFFI.h
  echo "cleaned"
  exit 0
fi

[[ -d /opt/homebrew/opt/rustup/bin ]] && path=(/opt/homebrew/opt/rustup/bin $path)

copy_if_changed() {
  mkdir -p "${2:h}"
  cmp -s "$1" "$2" || cp "$1" "$2"
}

echo "rust core"
generated=$(mktemp -d)
(
  cd core
  cargo build --release --lib --quiet
  cargo run --release --quiet --bin uniffi-bindgen -- \
    generate --library "$here/$rust_lib.dylib" --language swift --out-dir "$generated" > /dev/null
)
copy_if_changed "$generated/OpenBoardCore.swift" Sources/OpenBoardCore/OpenBoardCore.swift
copy_if_changed "$generated/OpenBoardCoreFFI.h" Sources/OpenBoardCoreFFI/include/OpenBoardCoreFFI.h
rm -rf "$generated"

echo "swift app ($config)"
if [[ " $* " == *" --dmg "* ]]; then
  swift_scratch="$scratch/ship"
  test_tools=()
else
  swift_scratch="$scratch"
  test_tools=(-Xswiftc -DTEST_TOOLS)
fi
bin="$swift_scratch/$config/$name"
[[ -f "$bin" && "$rust_lib.a" -nt "$bin" ]] && rm -f "$bin"
build_log=$(mktemp)
swift_build() { swift build -c "$config" --product "$name" --scratch-path "$swift_scratch" "${test_tools[@]}" > "$build_log" 2>&1; }
if ! swift_build; then
  if [[ "$config" == release ]] && grep -q "due to signal" "$build_log"; then
    crash=$(grep -E -m3 "error:|While (evaluating|emitting|type-checking|SILGen|running pass)" "$build_log" | tr '\n' ' ')
    echo "the compiler crashed with -Osize; trying -O ($crash)"
    [[ -n "${CI:-}" ]] && echo "::warning title=Swift compiler crashed with -Osize, retried with -O::$crash"
    export OPENBOARD_SWIFT_OPTIMIZE=-O
    swift_build && build_ok=1
  fi
  if [[ -z "${build_ok:-}" ]]; then
    grep -E "error|warning:" "$build_log" | grep -v "^\[" || tail -20 "$build_log"
    if [[ -n "${CI:-}" ]]; then
      grep -E -m8 "error:|Stack dump|While (evaluating|emitting|type-checking|SILGen|running pass)" "$build_log" | while IFS= read -r line; do echo "::error title=swift build::$line"; done
      tail -150 "$build_log"
    else
      grep -E -A3 "Stack dump|While (evaluating|emitting|type-checking|SILGen|running pass)" "$build_log" | head -40
    fi
    rm -f "$build_log"
    echo "build failed"
    exit 1
  fi
fi
grep -E "warning:" "$build_log" | grep -v -e "OpenBoardCore/OpenBoardCore.swift" -e "search path '/Library/Developer/CommandLineTools/Developer" || true
rm -f "$build_log"
stale=$(find Sources -name '*.swift' -newer "$bin" | head -1)
[[ -z "$stale" ]] || { echo "build failed: binary is older than $stale"; exit 1; }

icon_style=${APP_ICON:-$(defaults read com.igorsyrbu.openboard appIcon 2>/dev/null || echo columns)}
icon_look=${APP_ICON_LOOK:-$(defaults read com.igorsyrbu.openboard appIconLook 2>/dev/null || echo light)}
icon_tool="$scratch/make_icon"
if [[ ! -x "$icon_tool" || tools/make_icon.swift -nt "$icon_tool" || Sources/$name/AppIconArt.swift -nt "$icon_tool" ]]; then
  swiftc -parse-as-library -O tools/make_icon.swift Sources/$name/AppIconArt.swift -o "$icon_tool"
fi
icon="$scratch/AppIcon-$icon_style-$icon_look.icns"
if [[ ! -f "$icon" || "$icon_tool" -nt "$icon" ]]; then
  iconset="$scratch/AppIcon.iconset"
  rm -rf "$iconset"
  "$icon_tool" "$icon_style" "$iconset" "$icon_look"
  iconutil -c icns "$iconset" -o "$icon"
fi

app="$HOME/Applications/$name.app"
mkdir -p "$HOME/Applications"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
[[ $config == release ]] && strip "$app/Contents/MacOS/$name"
cp "$icon" "$app/Contents/Resources/AppIcon.icns"
mkdir -p "$app/Contents/Helpers"
ln -s "../MacOS/$name" "$app/Contents/Helpers/openboard"
sed -e "s/__VERSION__/$version/" -e "s/__BUILD__/$(date +%Y%m%d%H%M)/" -e "s/__ICON__/$icon_style/" -e "s/__ICON_LOOK__/$icon_look/" Info.plist.in > "$app/Contents/Info.plist"
xattr -cr "$app"
codesign --force --sign "${SIGN_IDENTITY:--}" "$app" 2>&1 | grep -v "replacing existing signature" || true
echo "installed $app ($(du -sh "$app" | cut -f1))"
cli_link="$HOME/.local/bin/openboard"
mkdir -p "${cli_link:h}"
[[ -L "$cli_link" || ! -e "$cli_link" ]] && ln -sf "$app/Contents/Helpers/openboard" "$cli_link"
[[ ":$PATH:" == *":$HOME/.local/bin:"* ]] || echo "note: add ~/.local/bin to PATH to run openboard from anywhere"

if [[ " $* " == *" --dmg "* ]]; then
  mkdir -p dist
  stage=$(mktemp -d)
  cp -R "$app" "$stage/"
  ln -s /Applications "$stage/Applications"
  dmg="dist/$name-$version.dmg"
  hdiutil create -quiet -volname "$name" -srcfolder "$stage" -ov -format UDZO "$dmg"
  rm -rf "$stage"
  echo "wrote $dmg ($(du -h "$dmg" | cut -f1))"
fi

if [[ " $* " == *" --open "* ]]; then
  osascript -e "quit app \"$name\"" 2>/dev/null || true
  sleep 0.5
  open "$app"
fi
