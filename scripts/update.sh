#!/bin/zsh
# Updates and re-signs CopyTube on the iPhone, four days after the last time it succeeded.
# Until it succeeds, each scheduled run tries again. Usage: scripts/update.sh [--force]
set -u
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
cd "${0:A:h}/.." || exit 1
[[ -f scripts/device.env ]] || { print "Copy scripts/device.env.example to scripts/device.env first"; exit 1; }
source scripts/device.env
STATE=build/update-state          # last line: when the signature expires (seconds)

log() { print -r -- "$(date '+%F %T') $*"; }
mkdir -p build
# A free signature lasts 7 days; with 3 or fewer left, 4 days have passed.
expires=0
[[ -f $STATE ]] && expires=$(tail -1 $STATE)
if [[ ${1:-} != --force ]] && (( expires - $(date +%s) > 3 * 86400 )); then
  exit 0        # not due yet
fi
# The background copy follows GitHub; the working copy is left alone.
[[ $PWD == $HOME/Developer/* ]] && git pull --ff-only -q 2>/dev/null
if ! xcrun devicectl device info details --device $DEVICE --timeout 30 >/dev/null 2>&1; then
  log "iPhone not reachable; will try again later"
  if (( expires > 0 && expires - $(date +%s) < 86400 )); then
    osascript -e 'display notification "簽章剩不到 1 天或已到期，請讓 iPhone 連上同一個網路" with title "CopyTube"' 2>/dev/null
  fi
  exit 0
fi

# Xcode reuses a signing profile until it expires. Set aside ours so a fresh 7 days is issued.
mkdir -p build/old-profiles
for p in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"/*.mobileprovision(N); do
  security cms -D -i "$p" 2>/dev/null | grep -q "$TEAM\..*\.MyTube<" && mv "$p" build/old-profiles/
done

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
date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$date_text" +%s > $STATE
log "installed, signature valid until $date_text"
