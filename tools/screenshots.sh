#!/bin/zsh
# Full screenshot pass from a clean install (needs a built Debug app: see README).
#   tools/screenshots.sh
set -e
cd "$(dirname "$0")/.."
source tools/.sims
P=build/dd/Build/Products
xcrun simctl --set $SET uninstall $WATCH com.jamespan.boxbox.watchkitapp 2>/dev/null || true
xcrun simctl --set $SET uninstall $PHONE com.jamespan.boxbox 2>/dev/null || true
xcrun simctl --set $SET install $PHONE $P/Debug-iphonesimulator/BoxBox.app
xcrun simctl --set $SET install $WATCH $P/Debug-watchsimulator/BoxBoxWatch.app
xcrun simctl --set $SET status_bar $PHONE override --time "14:20" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
C=(-clock 14:20)
tools/shoot.sh phone 01-dashboard -demo $C -tab race
tools/shoot.sh phone 02-timing $C -tab timing
tools/shoot.sh phone 03-telemetry $C -tab telemetry
tools/shoot.sh phone 04-garage $C -tab garage
tools/shoot.sh phone 05-widget-gallery $C -gallery
tools/shoot.sh phone 06-widget-gallery-large $C -gallery large
tools/shoot.sh phone 07-setup $C -tab setup
WAIT=9 tools/shoot.sh phone 08-onboarding $C -onboarding
tools/shoot.sh phone 09-dashboard-neon -demo $C -tab race -livery neon
tools/shoot.sh phone 01b-dashboard-glacier $C -tab race -livery glacier
tools/shoot.sh phone 01-dashboard $C -tab race -livery verde
WAIT=10 tools/shoot.sh watch 10-watch-race -demo $C
WAIT=8 tools/shoot.sh watch 11-watch-tyres $C -page 1
WAIT=8 tools/shoot.sh watch 12-watch-crown $C -page 2
WAIT=8 tools/shoot.sh watch 13-watch-complications $C -gallery
