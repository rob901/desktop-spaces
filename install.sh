#!/bin/sh
# Install the Desktops menu bar tool into Hammerspoon.
set -e
REPO="$(cd "$(dirname "$0")" && pwd)"
HS="$HOME/.hammerspoon"

if [ ! -d /Applications/Hammerspoon.app ]; then
  echo "Hammerspoon isn't installed. Run: brew install --cask hammerspoon" >&2
  exit 1
fi

mkdir -p "$HS"
ln -sfn "$REPO/hammerspoon/desktops" "$HS/desktops"
echo "Linked $HS/desktops -> $REPO/hammerspoon/desktops"

if [ ! -f "$HS/init.lua" ]; then
  cp "$REPO/hammerspoon/init.lua" "$HS/init.lua"
  echo "Created $HS/init.lua"
elif ! grep -q 'require("desktops")' "$HS/init.lua"; then
  printf '\n' >> "$HS/init.lua"
  cat "$REPO/hammerspoon/init.lua" >> "$HS/init.lua"
  echo "Added Desktops to your existing $HS/init.lua"
else
  echo "$HS/init.lua already loads Desktops"
fi

# Reload Hammerspoon and check that Desktops loaded from this copy.
manual() {
  echo "$1"
  echo "Reload Hammerspoon by hand (menu bar hammer icon -> Reload Config)."
  exit 0
}

HSCLI="$(command -v hs || true)"
for p in /opt/homebrew/bin/hs /usr/local/bin/hs; do
  [ -z "$HSCLI" ] && [ -x "$p" ] && HSCLI="$p"
done
[ -n "$HSCLI" ] || manual "The hs command-line tool isn't installed, so I can't reload for you."
pgrep -xq Hammerspoon || manual "Hammerspoon isn't running."

# Run a Hammerspoon command and print what it returns (in quiet mode hs
# shows only the result, not print() output). The hs tool can hang, so it
# gets a hard 6-second limit.
OUT="$(mktemp -t desktops-install)"
trap 'rm -f "$OUT"' EXIT
hsrun() {
  "$HSCLI" -q -t 3 -c "$1" >"$OUT" 2>/dev/null &
  pid=$!
  ( sleep 6; kill "$pid" 2>/dev/null ) >/dev/null 2>&1 &
  killer=$!
  wait "$pid" 2>/dev/null || true
  kill "$killer" 2>/dev/null || true
  wait "$killer" 2>/dev/null || true
  cat "$OUT"
}

# Mark the running instance, then reload. A reload clears the mark, so
# "mark gone, Desktops present" means the fresh load worked.
hsrun '_desktopsInstallMark = true; return "marked"' | grep -q marked \
  || manual "Couldn't reach Hammerspoon from the command line."
# The reload cuts the hs connection, so don't wait on this one.
"$HSCLI" -q -t 2 -c 'hs.timer.doAfter(0.5, hs.reload); return "queued"' >/dev/null 2>&1 &
RELOADER=$!
( sleep 5; kill "$RELOADER" 2>/dev/null ) >/dev/null 2>&1 &

CHECK='return _desktopsInstallMark and "old" or (desktops and desktops.start and "ok" or "failed")'
result=""
i=0
while [ $i -lt 10 ]; do
  sleep 1
  result="$(hsrun "$CHECK" | tr -d '[:space:]')"
  [ "$result" = ok ] || [ "$result" = failed ] && break
  i=$((i + 1))
done

case "$result" in
  ok)     echo "Reloaded Hammerspoon: Desktops is running from $REPO" ;;
  failed) echo "Reloaded Hammerspoon, but Desktops failed to load. See the Hammerspoon console." >&2; exit 1 ;;
  *)      manual "Couldn't confirm the reload." ;;
esac
