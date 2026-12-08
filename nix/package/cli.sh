runtimeDir="${XDG_RUNTIME_DIR:-/tmp}/pangu"
brightnessState="$runtimeDir/brightness"

die() {
	echo "pangu: $*" >&2
	exit 1
}

shellPid() {
	local pid
	pid=$(systemctl --user show --property MainPID --value pangu.service 2>/dev/null || true)
	if [ -n "$pid" ] && [ "$pid" != "0" ]; then
		printf '%s' "$pid"
		return 0
	fi
	pid=$(pgrep -fn "quickshell.*$shellRoot/shell\\.qml" 2>/dev/null || pgrep -fn 'quickshell.*/shell\.qml$' 2>/dev/null || true)
	printf '%s' "$pid"
}

ipc() {
	local pid
	pid=$(shellPid)
	[ -n "$pid" ] || die "not running"
	qs ipc --pid "$pid" call "$@" >/dev/null
}

percentToUnit() {
	LC_ALL=C awk -v value="$1" 'BEGIN { printf "%.2f", value / 100 }'
}

listBrightness() {
	bash "$shellRoot/scripts/brightness_list.sh"
}

saveBrightness() {
	local monitor="$1" current
	mkdir -p "$runtimeDir"
	if [ -z "$monitor" ]; then
		local tmpState
		tmpState=$(mktemp "$runtimeDir/brightness.XXXXXX")
		if listBrightness | cut -d: -f1,2 >"$tmpState" && [ -s "$tmpState" ]; then
			mv -- "$tmpState" "$brightnessState"
		else
			rm -f -- "$tmpState"
			die "no monitor brightness reported"
		fi
		return
	fi
	current=$(listBrightness | awk -F: -v mon="$monitor" '$1 == mon { print $2; exit }')
	[ -n "$current" ] || die "no brightness reported for monitor $monitor"
	if [ -f "$brightnessState" ]; then
		local tmpState
		tmpState=$(mktemp "$runtimeDir/brightness.XXXXXX")
		awk -F: -v mon="$monitor" '$1 != mon' "$brightnessState" >"$tmpState"
		mv -- "$tmpState" "$brightnessState"
	fi
	printf '%s:%s\n' "$monitor" "$current" >>"$brightnessState"
}

restoreBrightness() {
	local monitor="$1" name value
	[ -f "$brightnessState" ] || die "no saved brightness; run 'pangu brightness -s' first"
	while IFS=: read -r name value; do
		[ -n "$name" ] && [ -n "$value" ] || continue
		[ -z "$monitor" ] || [ "$monitor" = "$name" ] || continue
		ipc brightness set "$(percentToUnit "$value")" "$name"
	done <"$brightnessState"
}

usage() {
	cat <<-EOF
		Pangu $version — desktop shell control

		Usage: pangu [COMMAND]

		  (none)                          Run the shell (this is what the user service execs)
		  run <target>                    Open a shell surface (launcher, dashboard, overview, ...)
		  lock                            Activate the lockscreen
		  idle <action>                   Forward an idle IPC command
		  reload                          Restart the shell service
		  quit                            Stop the shell service
		  screen on|off                   Toggle DPMS on all outputs
		  suspend                         Suspend the system
		  brightness <0-100> [monitor] [-s] Set brightness (optionally save first)
		  brightness +N|-N [monitor]      Adjust brightness relatively
		  brightness -s [monitor]         Save current brightness
		  brightness -r [monitor]         Restore saved brightness
		  brightness -l                   List monitors and their brightness
		  version                         Print the shell version
	EOF
}

prepareStateDirs() {
	local configDir="${XDG_CONFIG_HOME:-$HOME/.config}/pangu"
	local dataDir="${XDG_DATA_HOME:-$HOME/.local/share}/pangu"
	local cacheDir="${XDG_CACHE_HOME:-$HOME/.cache}/pangu"
	mkdir -p "$runtimeDir" "$configDir/config" "$configDir/colors" "$dataDir" "$cacheDir"
	if [ ! -s "$cacheDir/colors.json" ] && [ -f "$shellRoot/assets/matugen/default-dark.json" ]; then
		local tmpColors
		tmpColors=$(mktemp "$cacheDir/colors.json.XXXXXX")
		cp -- "$shellRoot/assets/matugen/default-dark.json" "$tmpColors"
		mv -- "$tmpColors" "$cacheDir/colors.json"
	fi
}

case "${1:-}" in
"")
	if command -v gsettings >/dev/null 2>&1; then
		if icon_theme=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null); then
			QS_ICON_THEME=${icon_theme//\'/}
			export QS_ICON_THEME
		fi
	fi
	if [ -z "${YDOTOOL_SOCKET:-}" ] && [ -S /run/ydotoold/socket ]; then
		export YDOTOOL_SOCKET=/run/ydotoold/socket # programs.ydotool omits systemd --user
	fi
	if [ -z "${PANGU_PETS_ENABLE:-}" ] && PATH="${PANGU_USER_PATH:-}" command -v qs-vpets >/dev/null 2>&1; then
		export PANGU_PETS_ENABLE=1
	fi
	export QT_QPA_PLATFORMTHEME="${QT_QPA_PLATFORMTHEME:-qt6ct}"
	unset HL_INITIAL_WORKSPACE_TOKEN
	prepareStateDirs
	exec qs -p "$shellRoot/shell.qml"
	;;
run)
	[ -n "${2:-}" ] || die "run needs a target"
	shift
	ipc pangu run "$*"
	;;
lock)
	ipc pangu run lockscreen
	;;
idle)
	shift
	ipc idle "$@"
	;;
reload)
	systemctl --user restart pangu.service
	;;
quit)
	systemctl --user stop pangu.service
	;;
screen)
	case "${2:-}" in
	on | off)
		if command -v hyprctl >/dev/null 2>&1 && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
			hyprctl dispatch "hl.dsp.dpms({ action = \"$2\" })" >/dev/null 2>&1 \
				|| hyprctl dispatch dpms "$2" >/dev/null 2>&1 \
				|| ipc pangu run "screen-$2"
		else
			ipc pangu run "screen-$2"
		fi
		;;
	*) die "usage: pangu screen on|off" ;;
	esac
	;;
suspend)
	systemctl suspend
	;;
brightness)
	case "${2:-}" in
	-l | --list)
		listBrightness
		;;
	-s | --save)
		saveBrightness "${3:-}"
		;;
	-r | --restore)
		restoreBrightness "${3:-}"
		;;
	[+-][0-9]*)
		[[ "$2" =~ ^[+-][0-9]+$ ]] || die "usage: pangu brightness <0-100|+N|-N|-s|-r|-l> [monitor]"
		ipc brightness adjust "$(percentToUnit "$2")" "${3:-}"
		;;
	[0-9]*)
		[[ "$2" =~ ^[0-9]+$ ]] && [ "$2" -le 100 ] || die "brightness must be between 0 and 100"
		monitor="${3:-}"
		case "$monitor" in
		-s | --save)
			monitor=""
			saveBrightness ""
			;;
		esac
		case "${4:-}" in
		-s | --save) saveBrightness "$monitor" ;;
		esac
		ipc brightness set "$(percentToUnit "$2")" "$monitor"
		;;
	*)
		die "usage: pangu brightness <0-100|+N|-N|-s|-r|-l> [monitor]"
		;;
	esac
	;;
version | -v | --version)
	echo "$version"
	;;
help | -h | --help)
	usage
	;;
*)
	die "unknown command '$1' (try 'pangu help')"
	;;
esac
