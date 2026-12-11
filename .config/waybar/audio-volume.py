#!/usr/bin/python3
"""Show and control the sink currently carrying audio, preferring Bluetooth."""

import json
import re
import subprocess
import sys


def pactl(*args):
    return subprocess.run(
        ["pactl", *args],
        check=True,
        capture_output=True,
        text=True,
        timeout=3,
    ).stdout


def sinks():
    entries = {}
    for line in pactl("list", "short", "sinks").splitlines():
        fields = line.split("\t")
        if len(fields) >= 5:
            entries[fields[0]] = {
                "id": fields[0],
                "name": fields[1],
                "state": fields[4],
            }

    details = pactl("list", "sinks")
    for block in re.split(r"(?=^Sink #)", details, flags=re.MULTILINE):
        index = re.search(r"^Sink #(\d+)", block, flags=re.MULTILINE)
        name = re.search(r"^\s*Name: (.+)$", block, flags=re.MULTILINE)
        description = re.search(r"^\s*Description: (.+)$", block, flags=re.MULTILINE)
        if index and name and index.group(1) in entries:
            entries[index.group(1)]["description"] = (
                description.group(1).strip() if description else name.group(1).strip()
            )
            entries[index.group(1)]["name"] = name.group(1).strip()
            mute = re.search(r"^\s*Mute: (yes|no)$", block, flags=re.MULTILINE)
            volume = re.search(r"/\s*(\d+)%\s*/", block)
            entries[index.group(1)]["muted"] = bool(mute and mute.group(1) == "yes")
            entries[index.group(1)]["volume"] = int(volume.group(1)) if volume else 0
    return entries


def selected_sink():
    available = sinks()
    if not available:
        raise RuntimeError("No audio output is available")

    default_name = pactl("get-default-sink").strip()
    default = next((sink for sink in available.values() if sink["name"] == default_name), None)
    active_ids = {
        fields[1]
        for line in pactl("list", "short", "sink-inputs").splitlines()
        if len(fields := line.split("\t")) >= 2
    }
    active = [sink for sink in available.values() if sink["id"] in active_ids]
    active_bluetooth = [sink for sink in active if sink["name"].startswith("bluez_output.")]

    if active_bluetooth:
        return next((sink for sink in active_bluetooth if sink["state"] == "RUNNING"), active_bluetooth[0])
    if default and default in active:
        return default
    if active:
        return next((sink for sink in active if sink["state"] == "RUNNING"), active[0])

    bluetooth = [sink for sink in available.values() if sink["name"].startswith("bluez_output.")]
    if bluetooth:
        return next((sink for sink in bluetooth if sink["state"] == "RUNNING"), bluetooth[0])
    return default or next(iter(available.values()))


def update(action):
    sink = selected_sink()
    name = sink["name"]
    if action == "mute":
        subprocess.run(["pactl", "set-sink-mute", name, "toggle"], check=True, timeout=3)
    elif action in {"up", "down"}:
        step = 5 if action == "up" else -5
        volume = max(0, min(100, sink["volume"] + step))
        subprocess.run(["pactl", "set-sink-volume", name, f"{volume}%"], check=True, timeout=3)


def show():
    sink = selected_sink()
    volume = sink["volume"]
    if sink["muted"]:
        icon = ""
        css_class = "muted"
        state = "muted"
    elif volume < 34:
        icon = ""
        css_class = "bluetooth" if sink["name"].startswith("bluez_output.") else "default"
        state = "low"
    elif volume < 67:
        icon = ""
        css_class = "bluetooth" if sink["name"].startswith("bluez_output.") else "default"
        state = "medium"
    else:
        icon = ""
        css_class = "bluetooth" if sink["name"].startswith("bluez_output.") else "default"
        state = "high"

    is_bluetooth = sink["name"].startswith("bluez_output.")
    description = sink.get("description", sink["name"])
    tooltip = f"{description}: {volume}% · {state}"
    if is_bluetooth:
        tooltip = f"Bluetooth · {tooltip}"
    print(
        json.dumps(
            {
                "text": f'<span font_desc="Font Awesome 7 Free Solid 10">{icon}</span> {volume}%',
                "class": css_class,
                "tooltip": tooltip,
            },
            ensure_ascii=False,
        )
    )


def main():
    action = sys.argv[1] if len(sys.argv) > 1 else "status"
    try:
        if action == "status":
            show()
        elif action in {"up", "down", "mute"}:
            update(action)
        else:
            raise ValueError(f"Unknown action: {action}")
    except (OSError, RuntimeError, subprocess.SubprocessError, ValueError):
        if action == "status":
            print(json.dumps({"text": "", "class": "unavailable", "tooltip": "Audio output unavailable"}))


if __name__ == "__main__":
    main()
