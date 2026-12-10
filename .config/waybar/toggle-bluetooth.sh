#!/bin/sh

powered=$(bluetoothctl show 2>/dev/null | sed -n 's/^[[:space:]]*Powered: //p' | head -n 1)

case "$powered" in
    yes) bluetoothctl power off ;;
    no) bluetoothctl power on ;;
esac
