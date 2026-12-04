#!/bin/zsh
# Screenshot helper for the simulator pair in tools/.sims (a device set outside $HOME; see README.md, Needs you).
#   tools/shoot.sh phone <name> [launch args...]   e.g. tools/shoot.sh phone 02-timing -demo -clock 14:20 -tab timing
#   tools/shoot.sh watch <name> [launch args...]
cd "$(dirname "$0")/.."
source tools/.sims
device=$PHONE; bundle=com.jamespan.boxbox
[[ $1 == watch ]] && { device=$WATCH; bundle=com.jamespan.boxbox.watchkitapp; }
name=$2; shift 2
xcrun simctl --set $SET launch --terminate-running-process $device $bundle "$@" >/dev/null
sleep ${WAIT:-7}
xcrun simctl --set $SET io $device screenshot screenshots/$name.png >/dev/null && echo "screenshots/$name.png"
