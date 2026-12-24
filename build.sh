#!/bin/zsh
# Usage: ./build.sh            Run tests and build the app into build/
#        ./build.sh install    Same, then install the app to /Applications. A running app is quit and opened again.
set -euo pipefail
cd "$(dirname "$0")"

NAME="Paper Plane.app"
APP="build/$NAME"
CONTENTS="$APP/Contents"
OBJ=build/obj

fail() { echo "error: $1" >&2; exit 1; }

# Use the active Xcode or Command Line Tools, whichever `xcode-select` (or DEVELOPER_DIR) points to.
SWIFTC=$(xcrun --find swiftc 2>/dev/null) || fail "Swift compiler not found. Install Xcode 15 or later, or run: xcode-select --install"
DEFAULT_SDK=$(xcrun --sdk macosx --show-sdk-path 2>/dev/null) || fail "macOS SDK not found. Check: xcode-select -p"
BUNDLE_ID=$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)
MIN_OS=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
TARGET="$(uname -m)-apple-macosx$MIN_OS"

# Start with the toolchain's own SDK. If it doesn't work with this compiler, try the others next to it, newest first.
# Set SDK=/path/to/MacOSX.sdk to choose one yourself.
probe() { "$SWIFTC" -swift-version 5 -sdk "$1" -target $TARGET -typecheck -parse-as-library Tools/sdk-probe.swift }
find_sdk() {
  local sdk
  for sdk in "$DEFAULT_SDK" "${DEFAULT_SDK:h}"/MacOSX*.sdk(N/nOn); do
    if probe "$sdk" &>/dev/null; then echo "$sdk"; return; fi
  done
  probe "$DEFAULT_SDK" >&2 || return 1
}
SDK=${SDK:-$(find_sdk)} || fail "No installed macOS SDK works with this compiler. Update Xcode or Command Line Tools."
SDK=${SDK:A}
export SDKROOT=$SDK   # The linker records this SDK's version in the app, which decides the look macOS gives it.
FLAGS=(-swift-version 5 -sdk "$SDK" -target $TARGET)
echo "Using ${SDK:t} for $TARGET"

run_tests() {
  "$SWIFTC" $FLAGS Sources/Core/*.swift Tests/main.swift -o $OBJ/tests &&
    $OBJ/tests Resources/seed
}

build_app() {
  "$SWIFTC" $FLAGS -O -wmo -parse-as-library Sources/{Core,App}/*.swift -o "$CONTENTS/MacOS/PaperPlane"
}

build_icon() {
  "$SWIFTC" $FLAGS Tools/icon.swift -o $OBJ/icon &&
    $OBJ/icon $OBJ/AppIcon.iconset &&
    iconutil -c icns $OBJ/AppIcon.iconset -o "$CONTENTS/Resources/AppIcon.icns"
}

mkdir -p $OBJ "$CONTENTS"/{MacOS,Resources}

# Independent steps run in parallel. Waiting on each PID makes any failure stop the script.
pids=()
run_tests & pids+=($!)
build_app & pids+=($!)
build_icon & pids+=($!)
for pid in $pids; do wait $pid; done

cp Resources/Info.plist "$CONTENTS/"
cp LICENSE Resources/catalog.json "$CONTENTS/Resources/"
rsync -a --delete Resources/seed "$CONTENTS/Resources/"
# Without a certificate, macOS would treat every build as a different app and keep the previous build's reminders. A fixed identity avoids that.
codesign --force --sign - --requirements "=designated => identifier \"$BUNDLE_ID\"" "$APP"
codesign --verify --strict "$APP"

sdk_version=$(plutil -extract Version raw "$SDK/SDKSettings.json")
otool -l "$CONTENTS/MacOS/PaperPlane" | grep -A4 LC_BUILD_VERSION | grep -qE "sdk ${sdk_version//./\\.}$" ||
  fail "The app was not marked as built with SDK $sdk_version."
echo "Built: $APP"

running() { pgrep -U $UID -f "/$NAME/Contents/MacOS/PaperPlane\$" }

# Everything is saved as soon as it changes, so the app can be stopped at any time.
quit_app() {
  pkill -U $UID -f "/$NAME/Contents/MacOS/PaperPlane\$" || true
  for _ in {1..50}; do running >/dev/null || return 0; sleep 0.1; done
  fail "Paper Plane is still running. Quit it from its menu bar panel, then try again."
}

if [[ "${1:-}" == install ]]; then
  DEST="/Applications/$NAME" NEW="/Applications/.$NAME.new"
  rm -rf "$NEW"
  ditto "$APP" "$NEW"              # Copied in full first, so a failed copy leaves the installed app as it was
  was_running=$(running || true)
  [[ -z "$was_running" ]] || quit_app
  rm -rf "$DEST"                   # Replaced as a whole, so no file from the old version stays behind
  mv "$NEW" "$DEST"
  echo "Installed: $DEST"
  if [[ -n "$was_running" ]]; then open "$DEST"; echo "Reopened Paper Plane"; fi
fi
