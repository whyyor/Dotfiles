#!/bin/zsh
# usage: find-min.sh <udid> <bundle-id> <label> [label ...]
# Disables one service at a time and restores any that break boot or the app.
U=$1; APP=$2; shift 2
HERE=${0:a:h}
export SETTLE=${SETTLE:-15}

# launchctl needs a booted device, so every change is made after a good boot.
set_state() { perl -e 'alarm 30; exec @ARGV' xcrun simctl spawn $U launchctl $1 system/$2 2>/dev/null; }

for label in $@; do
  set_state disable $label || { echo "SKIP $label (could not disable)"; continue; }
  result=$($HERE/measure.sh $U one-$label $APP 2>&1)
  if [[ $result == *"$APP: alive"* && $result == *"logs: ok"* ]]; then
    echo "CUT  $label | $(grep '^idle' <<<$result)"
  else
    echo "KEEP $label | $(grep -E 'BLOCKED|FAILED' <<<$result | head -1)"
    set_state enable $label || echo "WARN could not restore $label"
  fi
done
