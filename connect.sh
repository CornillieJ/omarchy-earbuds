#!/bin/bash
# Runs detached from the overlay so it can close at once; progress shows as a notification.
# Usage: connect.sh connect|disconnect <mac> <name>

action=$1
mac=$2
name=$3
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/jeffrey.earbuds"

if [[ $action == disconnect ]]; then
  bluetoothctl disconnect "$mac" >/dev/null
  notify-send -a Earbuds "$name disconnected"
  exit 0
fi

id=$(notify-send -p -a Earbuds "Connecting $name…")
# The first page often times out while the buds are still busy with the phone.
for _ in 1 2 3; do
  if bluetoothctl connect "$mac" 2>&1 | grep -q 'Connection successful'; then
    mkdir -p "$state_dir"
    echo "$mac" >"$state_dir/last"
    notify-send -r "$id" -a Earbuds "$name connected"
    exit 0
  fi
  sleep 1
done
notify-send -r "$id" -u critical -a Earbuds "Couldn't reach $name" "Are they out of the case?"
