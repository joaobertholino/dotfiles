#!/usr/bin/env bash
set -euo pipefail

case "${1:---toggle}" in
    --landscape)
        target=0
        label="Landscape"
        ;;
    --toggle)
        monitor="HDMI-A-1"
        transform=$(hyprctl monitors -j | jq -er --arg monitor "$monitor" '.[] | select(.name == $monitor) | .transform')
        if [[ "$transform" == "0" ]]; then
            target=1
            label="Portrait"
        else
            target=0
            label="Landscape"
        fi
        ;;
    *)
        printf 'Usage: %s [--landscape|--toggle]\n' "$0" >&2
        exit 2
        ;;
esac

if [[ "$target" == "0" ]]; then
    tablet_rotation=2
else
    tablet_rotation=1
fi

python3 - "$target" "$tablet_rotation" <<'PYTHON'
from pathlib import Path
import os,re,sys
monitor_rotation=int(sys.argv[1])
tablet_rotation=int(sys.argv[2])
assert monitor_rotation in (0,1)
assert tablet_rotation in (1,2)
base=Path.home()/'.config/hypr/modules'
changes=[]
for name,rotation in [('monitors.lua',monitor_rotation),('input.lua',tablet_rotation)]:
    path=base/name
    text,count=re.subn(r'(?m)^(\s*transform\s*=\s*)[0-7](\s*,)',lambda m:m[1]+str(rotation)+m[2],path.read_text())
    if count!=1:
        raise SystemExit('Expected exactly one orientation setting in '+str(path))
    changes.append((path,text))
for path,text in changes:
    temporary=path.with_name('.'+path.name+'.orientation')
    temporary.write_text(text)
    temporary.chmod(path.stat().st_mode & 0o777)
    os.replace(temporary,path)
PYTHON

hyprctl reload
notify-send --app-name=Hyprland 'Display and tablet orientation' "$label"
