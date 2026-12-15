#!/usr/bin/env bash

SWITCH="$HOME/.cache/statusbar_$(basename "$0")"
SIDETONE="$HOME/.cache/statusbar_headset_sidetone"

# shellcheck disable=SC1091
{
    [ -e "$HOME/.local/bin/statusbar/libbat" ] && . "$HOME/.local/bin/statusbar/libbat"
    [ -e "$HOME/.local/bin/statusbar/libbar" ] && . "$HOME/.local/bin/statusbar/libbar"
}

watch=false
while getopts "jw" opt; do
    case $opt in
        j) export json=true ;;
        w) watch=true ;;
        *) echo "Invalid option: -$OPTARG" >&2 ;;
    esac
done
shift $((OPTIND - 1))

libbar_required_commands headsetcontrol jq timeout

# shellcheck disable=SC2034
{
    libbar_json_icons["headphones"]="headphones"
    libbar_json_icons["headphones_not_connected"]="headphones_not_connected"
    libbar_icons["headphones"]="󰋋"
    libbar_icons["headphones_not_connected"]="󰟎"
}

capacity=-1
status=unknown

_headset_sidetone() {
    if [ -e "$SIDETONE" ]; then
        rm "$SIDETONE"

        notify-send -i audio-headset "Headset" "Sidetone enabled"
        headsetcontrol -s 100 >/dev/null
    else
        touch "$SIDETONE"

        notify-send -i audio-headset "Headset" "Sidetone disabled"
        headsetcontrol -s 0 >/dev/null
    fi
}

# The USB dongle stays enumerated when the headset powers off. Battery status
# is the disconnect signal: BATTERY_UNAVAILABLE, level -1. Exit 1 with
# device_count 0 means the adapter itself is absent.
_headset_query() {
    local raw rc parsed count bstatus level

    raw=$(timeout 3 headsetcontrol -b -o json 2>/dev/null)
    rc=$?
    if [ "$rc" -eq 124 ]; then
        return 1
    fi

    if ! parsed=$(printf '%s' "$raw" | jq -er '
        [
            (.device_count // 0 | tostring),
            (.devices[0].battery.status // "none"),
            (.devices[0].battery.level // -1 | tostring)
        ] | @tsv
    ' 2>/dev/null); then
        capacity=-1
        status=unknown
        return 0
    fi

    IFS=$'\t' read -r count bstatus level <<<"$parsed"
    capacity=$level
    case "$bstatus" in
        BATTERY_AVAILABLE) status=discharging ;;
        BATTERY_CHARGING) status=charging ;;
        BATTERY_UNAVAILABLE) status=disconnected ;;
        *) status=unknown ;;
    esac

    if [ "${count:-0}" -eq 0 ] || ! [[ "$capacity" =~ ^-?[0-9]+$ ]]; then
        capacity=-1
        status=unknown
    fi
}

_headset_render() {
    if [ "$status" = "unknown" ]; then
        libbar_output "headphones_not_connected" ""
        return
    fi
    if [ "$status" = "disconnected" ]; then
        # shellcheck disable=SC2154
        libbar_output "headphones_not_connected" "$ZWSP" "Warning" "$yellow"
        return
    fi

    libbat_update "$capacity" "$status"
    if [ -e "$SWITCH" ]; then
        # shellcheck disable=SC2154
        libbar_output "headphones" "$libbat_icon"
    else
        libbar_output "headphones" "$libbat_icon$capacity%"
    fi
}

# i3status-rs persistent mode redraws on each stdout line. Print only when the
# reading changes so the icon flips within one poll of the headset powering off.
_headset_watch() {
    local last="" line
    while true; do
        if _headset_query; then
            line=$(_headset_render)
            if [ "$line" != "$last" ]; then
                printf '%s\n' "$line"
                last=$line
            fi
        fi
        sleep 1
    done
}

if [ "$watch" = true ]; then
    _headset_watch
    exit 0
fi

_headset_query || true

if [ "$status" = "disconnected" ] && [ -n "$BLOCK_BUTTON" ]; then
    notify-send -a battery -i audio-headset "Headset" "Headset not connected"
elif [ "$status" != "unknown" ] && [ "$status" != "disconnected" ]; then
    libbat_update "$capacity" "$status"
    # shellcheck disable=SC2154
    case $BLOCK_BUTTON in
        1) notify-send -a battery -i "$libbat_notif_icon" "Headset Battery" "Capacity: $capacity%\nStatus: $status" ;;
        2) libbar_toggle_switch ;;
        3) _headset_sidetone ;;
    esac
fi

_headset_render
