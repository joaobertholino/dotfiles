#!/bin/sh

powered=$(bluetoothctl show 2>/dev/null | sed -n 's/^[[:space:]]*Powered: //p' | head -n 1)

case "$powered" in
    yes)
        printf '{"text":"󰂯","class":"on","tooltip":"Bluetooth enabled — click to disable"}\n'
        ;;
    no)
        printf '{"text":"󰂲","class":"off","tooltip":"Bluetooth disabled — click to enable"}\n'
        ;;
    *)
        printf '{"text":"󰂯","class":"unavailable","tooltip":"Bluetooth state unavailable"}\n'
        ;;
esac
