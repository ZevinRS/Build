#!/bin/bash
# Turn an unsigned LiveContainer .xcarchive into an .ipa (Payload/LiveContainer.app, zipped).
# Mirrors the standalone part of upstream's host/.github/build_github.sh.
# Usage: package-host.sh <path/to/archive.xcarchive> <output.ipa>
# APPHUB_VARIANT=lab turns the same build into AppHub Lab, the second host (see the Lab block below).
set -euo pipefail

archive="$1"
out="$2"
work="$(mktemp -d)"

cp -R "$archive/Products/Applications" "$work/Payload"

# Upstream's standalone IPA ships without the SideStore integration framework.
rm -rf "$work/Payload/LiveContainer.app/Frameworks/SideStoreSupport.framework"

# Every extension costs a free-account App ID (10 new per week). Keep only what we use:
#   LiveProcess.appex        kept: multitasking / iPad windows
#   ShareExtension.appex     removed: "Open in LiveContainer" from the share sheet
#   LaunchAppExtension.appex removed: Shortcuts "Launch App" action
# The bundle IDs of what remains must never change: a new ID costs another App ID.
rm -rf "$work/Payload/LiveContainer.app/PlugIns/ShareExtension.appex" \
       "$work/Payload/LiveContainer.app/PlugIns/LaunchAppExtension.appex" \
       "$work/Payload/LiveContainer.app/Extensions/LaunchAppExtension.appex"

app="$work/Payload/LiveContainer.app"
plist="$app/Info.plist"
pb() { /usr/libexec/PlistBuddy -c "$1" "$plist"; }
has() { /usr/libexec/PlistBuddy -c "Print $1" "$plist" >/dev/null 2>&1; }

# AppHub Lab: a second, independent host on the same phone, with its own apps and its own list
# (apphub-lists/lab.json in AppHub). It costs one App ID: its LiveProcess extension is dropped, so
# it has no multitask windows (classic mode only). Never change these values: a new bundle ID
# spends another App ID, and the URL scheme is what its home-screen shortcuts open.
if [ "${APPHUB_VARIANT:-main}" = lab ]; then
  rm -rf "$app/PlugIns/LiveProcess.appex"
  pb "Set :CFBundleIdentifier com.zevinrs.apphub.lab"
  pb "Set :CFBundleDisplayName AppHub Lab"
  pb "Set :CFBundleName AppHub Lab"
  # its own scheme, one of the three LiveContainer knows (upstream's second-LiveContainer scheme)
  pb "Set :CFBundleURLTypes:0:CFBundleURLName com.zevinrs.apphub.lab.urlscheme"
  pb "Set :CFBundleURLTypes:0:CFBundleURLSchemes:0 livecontainer2"
  while has ":CFBundleURLTypes:1"; do pb "Delete :CFBundleURLTypes:1"; done
  has ":UTExportedTypeDeclarations" && pb "Delete :UTExportedTypeDeclarations"
  # upstream's grey icon, as its own second LiveContainer uses
  pb "Set :CFBundleIconName AppIconGrey"
  has ":CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName" && pb "Set :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName AppIconGrey"
  has ":CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles:0" && pb "Set :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles:0 AppIconGrey60x60"
  has ":CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconName" && pb "Set :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconName AppIconGrey"
  has ":CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles:0" && pb "Set :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles:0 AppIconGrey60x60"
  has ":CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles:1" && pb "Set :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles:1 AppIconGrey76x76"
  # read by the AppHub tab (AppHubHost in AppHubRepo.swift)
  pb "Add :AppHubHostID string hostlab"
  pb "Add :AppHubList string lab"
  pb "Add :AppHubDefaultRepos array"
  pb "Add :AppHubDefaultRepos:0 string ZevinRS/AppHub"
  echo "Packaged as AppHub Lab"
fi

echo "Extensions shipped:"; ls "$app/PlugIns" 2>/dev/null || true

# Build number guests see through AppHubHost +info (hostBuild); also the AppHub tab's update check.
pb "Add :AppHubBuild string ${APPHUB_BUILD:-dev}"

(cd "$work" && zip -qr host.ipa Payload -x "._*" -x "*.DS_Store" -x "__MACOSX*")
mv "$work/host.ipa" "$out"
rm -rf "$work"

echo "Packaged $out ($(du -h "$out" | cut -f1))"
