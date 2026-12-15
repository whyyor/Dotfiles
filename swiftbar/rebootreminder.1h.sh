#!/bin/bash
# <xbar.title>reboot reminder</xbar.title>
# <xbar.var>number(VAR_RED_DAY=7): Show from this day</xbar.var>

VAR_RED_DAY=${VAR_RED_DAY:-7}
UP=$(uptime | sed 's/^ *//g')
DAYS=$(echo "$UP" | awk -F'[ ,:\t\n]+' '{ print (substr($5,1,1) == "d") ? $4 : 0 }')

# empty output hides the item in SwiftBar
[ "$DAYS" -lt "$VAR_RED_DAY" ] && exit 0

echo "[ ↑ $DAYS days ] | color=#ff0000 | size=12"
echo "---"
echo "$UP"
echo "Restart computer… | shell=/usr/bin/osascript | param1=-e | param2='tell app \"loginwindow\" to «event aevtrrst»' | terminal=false"
