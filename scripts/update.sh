#!/bin/zsh
# Rebuilds and reinstalls CopyTube on the iPhone when the code changed or the signature is close to expiring.
# Usage: scripts/update.sh [--force]
set -u
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
cd "${0:A:h}/.." || exit 1
[[ -f scripts/device.env ]] || { print "Copy scripts/device.env.example to scripts/device.env first"; exit 1; }
source scripts/device.env
STATE=build/update-state          # line 1: code fingerprint, line 2: signature expiry (seconds)

log() { print -r -- "$(date '+%F %T') $*"; }
mkdir -p build
# The background copy follows GitHub; the working copy is left alone.
[[ $PWD == $HOME/Developer/* ]] && git pull --ff-only -q 2>/dev/null
fingerprint=$(find Sources Resources project.yml -type f ! -name .DS_Store -print0 | sort -z | xargs -0 shasum | shasum | cut -d' ' -f1)
old=""; expires=0
[[ -f $STATE ]] && { old=$(sed -n 1p $STATE); expires=$(sed -n 2p $STATE); }
left=$(( expires - $(date +%s) ))

if [[ ${1:-} != --force && $fingerprint == $old && $left -gt 345600 ]]; then
  exit 0        # nothing to do
fi
if ! xcrun devicectl device info details --device $DEVICE --timeout 30 >/dev/null 2>&1; then
  log "iPhone not reachable; will try again later"; exit 0
fi

# Xcode reuses a signing profile until it expires. Set aside ours so a fresh 7 days is issued.
if (( left < 345600 )); then
  mkdir -p build/old-profiles
  for p in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"/*.mobileprovision(N); do
    security cms -D -i "$p" 2>/dev/null | grep -q "$TEAM.local.mytube.MyTube<" && mv "$p" build/old-profiles/
  done
fi

fail() {
  log "$1"
  osascript -e "display notification \"$1\" with title \"CopyTube 自動更新失敗\"" 2>/dev/null
  exit 1
}
xcodegen generate >/dev/null || fail "xcodegen failed"
xcodebuild -project MyTube.xcodeproj -scheme MyTube -destination "platform=iOS,id=$DEVICE" -derivedDataPath build \
  -allowProvisioningUpdates DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic build > build/update-build.log 2>&1 \
  || fail "build failed, see build/update-build.log"
app=build/Build/Products/Debug-iphoneos/MyTube.app
xcrun devicectl device install app --device $DEVICE $app >/dev/null 2>&1 || fail "install failed"

date_text=$(security cms -D -i $app/embedded.mobileprovision | plutil -extract ExpirationDate raw -o - -)
print -r -- "$fingerprint" > $STATE
date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$date_text" +%s >> $STATE
log "installed, signature valid until $date_text"
