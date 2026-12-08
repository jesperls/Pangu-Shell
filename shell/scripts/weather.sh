#!/usr/bin/env bash
set -euo pipefail

LOCATION="${1:-}"
MAX_RETRIES=2
RETRY_DELAY=2
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/pangu"
GEOIP_CACHE="$CACHE_DIR/geoip"
GEOCODE_CACHE_DIR="$CACHE_DIR/geocode"
GEOIP_TTL=86400
GEOCODE_TTL=604800

write_cache_atomic() {
	local target="$1" content="$2" tmp
	mkdir -p "$(dirname -- "$target")"
	tmp=$(mktemp "$target.XXXXXX") || return 1
	if printf '%s' "$content" >"$tmp" && mv -- "$tmp" "$target"; then
		return 0
	fi
	rm -f -- "$tmp"
	return 1
}

cache_fresh() {
	local file="$1" ttl="$2" mtime now
	[[ -s "$file" ]] || return 1
	mtime=$(stat -c %Y -- "$file" 2>/dev/null) || return 1
	now=$(date +%s)
	((now - mtime < ttl))
}

prune_geocode_cache() {
	[ -d "$GEOCODE_CACHE_DIR" ] || return 0
	local entry
	for entry in "$GEOCODE_CACHE_DIR"/*; do
		[ -f "$entry" ] || continue
		cache_fresh "$entry" "$GEOCODE_TTL" || rm -f -- "$entry"
	done
}

http_get() {
	local url="$1"
	local attempt=1
	local response=""

	while [[ $attempt -le $MAX_RETRIES ]]; do
		response=$(curl -sf --max-time 15 "$url" 2>/dev/null || true)
		if [[ -n "$response" && "$response" != "null" ]]; then
			printf '%s\n' "$response"
			return 0
		fi
		if [[ $attempt -lt $MAX_RETRIES ]]; then
			sleep "$RETRY_DELAY"
		fi
		attempt=$((attempt + 1))
	done

	return 1
}

get_geoip_coords() {
	if cache_fresh "$GEOIP_CACHE" "$GEOIP_TTL"; then
		cat "$GEOIP_CACHE"
		return 0
	fi

	local response
	response=$(http_get "https://ipapi.co/json/" || true)

	if [[ -z "$response" ]]; then
		printf '%s\n' '{"error": "GeoIP request failed"}'
		return 1
	fi

	local lat lon
	lat=$(printf '%s' "$response" | jq -r '.latitude // empty' 2>/dev/null || true)
	lon=$(printf '%s' "$response" | jq -r '.longitude // empty' 2>/dev/null || true)

	if [[ -z "$lat" || -z "$lon" ]]; then
		printf '%s\n' '{"error": "Could not determine location from GeoIP"}'
		return 1
	fi

	write_cache_atomic "$GEOIP_CACHE" "$lat,$lon" || true
	printf '%s\n' "$lat,$lon"
}

geocode_city() {
	local city="$1"
	local cache_key cache_file
	cache_key=$(printf '%s' "$city" | sha256sum | cut -d' ' -f1)
	cache_file="$GEOCODE_CACHE_DIR/$cache_key"

	if cache_fresh "$cache_file" "$GEOCODE_TTL"; then
		cat "$cache_file"
		return 0
	fi

	prune_geocode_cache

	local encoded_city
	encoded_city=$(printf '%s' "$city" | jq -sRr @uri)

	local response
	response=$(http_get "https://geocoding-api.open-meteo.com/v1/search?name=${encoded_city}" || true)

	if [[ -z "$response" ]]; then
		printf '%s\n' '{"error": "Geocoding request failed"}'
		return 1
	fi

	local lat lon
	lat=$(printf '%s' "$response" | jq -r '.results[0].latitude // empty' 2>/dev/null || true)
	lon=$(printf '%s' "$response" | jq -r '.results[0].longitude // empty' 2>/dev/null || true)

	if [[ -z "$lat" || -z "$lon" ]]; then
		printf '%s\n' '{"error": "City not found"}'
		return 1
	fi

	write_cache_atomic "$cache_file" "$lat,$lon" || true
	printf '%s\n' "$lat,$lon"
}

fetch_weather() {
	local lat="$1"
	local lon="$2"

	local url="https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&current_weather=true&daily=temperature_2m_max,temperature_2m_min,sunrise,sunset,weathercode&timezone=auto&forecast_days=7"

	local response
	response=$(http_get "$url" || true)

	if [[ -z "$response" ]]; then
		echo '{"error": "Weather API request failed"}'
		return 1
	fi

	local has_current has_daily
	has_current=$(printf '%s' "$response" | jq -r '.current_weather // empty' 2>/dev/null || true)
	has_daily=$(printf '%s' "$response" | jq -r '.daily // empty' 2>/dev/null || true)

	if [[ -z "$has_current" || -z "$has_daily" ]]; then
		echo '{"error": "Invalid weather API response"}'
		return 1
	fi

	printf '%s\n' "$response"
}

main() {
	local coords lat lon

	if [[ -z "$LOCATION" ]]; then
		coords=$(get_geoip_coords || true)
		if [[ -z "$coords" || "$coords" == "{"* ]]; then
			echo "${coords:-{\"error\": \"GeoIP request failed\"}}"
			exit 1
		fi
	elif [[ "$LOCATION" =~ ^-?[0-9]+\.?[0-9]*,-?[0-9]+\.?[0-9]*$ ]]; then
		coords="$LOCATION"
	else
		coords=$(geocode_city "$LOCATION" || true)
		if [[ -z "$coords" || "$coords" == "{"* ]]; then
			echo "${coords:-{\"error\": \"Geocoding request failed\"}}"
			exit 1
		fi
	fi

	lat="${coords%,*}"
	lon="${coords#*,}"

	fetch_weather "$lat" "$lon"
}

main
