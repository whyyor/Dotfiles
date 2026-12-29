#!/bin/zsh
# usage: measure.sh <udid> <stage-name> [bundle-id ...]
U=$1; STAGE=$2; shift 2
OUT=${SIMTAP_LITE_OUT:-$TMPDIR/simtap-lite}/$STAGE; mkdir -p $OUT
SETTLE=${SETTLE:-45}

xcrun simctl shutdown $U 2>/dev/null
start=$SECONDS
xcrun simctl boot $U
# A disabled service can block boot forever, so give up after BOOT_TIMEOUT.
if ! perl -e 'alarm shift; exec @ARGV' ${BOOT_TIMEOUT:-60} xcrun simctl bootstatus $U >$OUT/boot.log 2>&1; then
  echo "stage=$STAGE BOOT BLOCKED: $(tail -1 $OUT/boot.log)"; exit 2
fi
echo "stage=$STAGE boot=$((SECONDS-start))s"
sleep $SETTLE

root=$(pgrep -f "launchd_sim.*$U" | head -1)
# Direct children of launchd_sim are every simulator process.
measure() {
  local pids=($root $(pgrep -P $root))
  local args=(); for p in $pids; do args+=(-p $p); done
  footprint $args 2>/dev/null > $OUT/$1.txt
  echo "$1: procs=${#pids} $(grep 'Summary Footprint' $OUT/$1.txt)"
}

measure idle
# flutter run needs live logs to find the app's hot reload address.
lines=$(perl -e 'alarm 8; exec @ARGV' xcrun simctl spawn $U log stream --style compact 2>/dev/null | wc -l)
(( lines > 1 )) && echo "logs: ok" || echo "logs: FAILED"
for app in $@; do
  pid=$(perl -e 'alarm 30; exec @ARGV' xcrun simctl launch $U $app 2>$OUT/$app.err | awk '{print $NF}')
  sleep 12
  if [[ -n $pid ]] && kill -0 $pid 2>/dev/null; then
    echo "$app: alive $(footprint -p $pid 2>/dev/null | grep -o 'Footprint: [0-9]* [KMG]B' | head -1)"
  else
    echo "$app: FAILED $(head -c 300 $OUT/$app.err)"
  fi
  xcrun simctl io $U screenshot $OUT/$app.png >/dev/null 2>&1 && echo "shot $OUT/$app.png"
  measure with-$app
  xcrun simctl terminate $U $app 2>/dev/null
done
