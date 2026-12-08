#!/usr/bin/env bash
set -euo pipefail

internal_monitor_name() {
	local name=""
	if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
		local sock="${XDG_RUNTIME_DIR}/hypr/${HYPRLAND_INSTANCE_SIGNATURE}/.socket.sock"
		if [ -S "$sock" ]; then
			name=$(printf "j/monitors" | socat -T 2 - "UNIX-CONNECT:${sock}" 2>/dev/null \
				| jq -r '.[] | select(.name | test("edp|lvds|dsi"; "i")) | .name' | head -1 || true)
		fi
	fi
	printf '%s' "${name:-eDP-1}"
}

if command -v brightnessctl >/dev/null 2>&1; then
	while IFS= read -r device; do
		[ -n "$device" ] || continue
		CURRENT=$(brightnessctl -d "$device" g 2>/dev/null || true)
		MAX=$(brightnessctl -d "$device" m 2>/dev/null || true)
		if [[ "$CURRENT" =~ ^[0-9]+$ ]] && [[ "$MAX" =~ ^[0-9]+$ ]] && [ "$MAX" -gt 0 ]; then
			PERCENT=$(( (CURRENT * 100 + MAX / 2) / MAX ))
			MONITOR_NAME=$(internal_monitor_name)
			echo "${MONITOR_NAME}:${PERCENT}"
			break
		fi
	done < <(brightnessctl -l 2>/dev/null | grep "backlight" | awk -F"'" '{print $2}' || true)
fi

if command -v ddcutil >/dev/null 2>&1; then
	CURRENT_BUS=""
	CURRENT_CONNECTOR=""

	while IFS= read -r line; do
		if [[ "$line" =~ I2C\ bus:.*-([0-9]+)$ ]]; then
			CURRENT_BUS="${BASH_REMATCH[1]}"
		elif [[ "$line" =~ DRM\ connector:.*card[0-9]+-(.+)$ ]]; then
			CURRENT_CONNECTOR="${BASH_REMATCH[1]}"
		elif [[ "$line" =~ ^$ ]] && [ -n "$CURRENT_BUS" ] && [ -n "$CURRENT_CONNECTOR" ]; then
			BRIGHTNESS=$(ddcutil -b "$CURRENT_BUS" getvcp 10 --brief 2>/dev/null \
				| awk '$4 ~ /^[0-9]+$/ && $5 ~ /^[0-9]+$/ && $5 + 0 > 0 { printf "%d", ($4 * 100 + $5 / 2) / $5 }' || true)
			if [[ "$BRIGHTNESS" =~ ^[0-9]+$ ]]; then
				echo "${CURRENT_CONNECTOR}:${BRIGHTNESS}"
			fi
			CURRENT_BUS=""
			CURRENT_CONNECTOR=""
		fi
	done < <(ddcutil detect --brief 2>/dev/null || true; echo "")
fi
