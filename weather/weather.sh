#!/usr/bin/env bash

set -uo pipefail

# Nom		: weather.sh
# Description	: Ce script retourne des infos météorologique d'une ville dans le monde.
# 		        Nous utilisons l'api de open-meteo.com, la documentation peux être trouvé a  https://open-meteo.com/en/docs
#
# Auteur	: Franck Blanchard info@aztequemedia.com
#
# Dépendances:
#   - jq pour traiter les données au format json
#   - curl pour les requêtes réseaux

# Version du script
VERSION="0.10.0"
GITHUB_RAW_BASE="https://raw.githubusercontent.com/FranckBlanchard/shell-scripts"
VERSION_URL="${GITHUB_RAW_BASE}/master/weather/VERSION"

# Fichier mémorisant la dernière ville consultée
LAST_CITY_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/weather/last_city"

# Vérifie qu'une version respecte le format X.Y.Z
is_valid_version() {
	[[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

# Indique si une version est plus récente qu'une autre
version_is_newer() {
	local -a latest_parts current_parts
	local index

	IFS='.' read -r -a latest_parts <<<"$1"
	IFS='.' read -r -a current_parts <<<"$2"

	for ((index = 0; index < 3; index++)); do
		if ((10#${latest_parts[index]} > 10#${current_parts[index]})); then
			return 0
		elif ((10#${latest_parts[index]} < 10#${current_parts[index]})); then
			return 1
		fi
	done

	return 1
}

# Télécharge et installe la dernière version publiée du script
update() {
	local source_path="${BASH_SOURCE[0]}"
	local installed_path
	local latest_version
	local script_url
	local temp_file

	if ! command -v readlink >/dev/null 2>&1; then
		echo "Erreur : la commande 'readlink' est requise pour localiser le script." >&2
		return 1
	fi

	if [[ "$source_path" != */* ]]; then
		source_path=$(command -v -- "$source_path") || {
			echo "Erreur : impossible de localiser le script weather." >&2
			return 1
		}
	fi

	installed_path=$(readlink -f -- "$source_path") || {
		echo "Erreur : impossible de déterminer l'emplacement du script." >&2
		return 1
	}

	if ! latest_version=$(check_latest_version); then
		echo "Erreur : impossible de récupérer la dernière version." >&2
		return 1
	fi

	if ! is_valid_version "$latest_version"; then
		echo "Erreur : numéro de version distant invalide : '$latest_version'." >&2
		return 1
	fi

	if [[ "$latest_version" == "$VERSION" ]]; then
		echo "weather v$VERSION est déjà à jour."
		return 0
	fi

	if ! version_is_newer "$latest_version" "$VERSION"; then
		echo "Erreur : la version distante ($latest_version) est plus ancienne que la version installée ($VERSION)." >&2
		return 1
	fi

	script_url="${GITHUB_RAW_BASE}/weather-v${latest_version}/weather/weather.sh"
	temp_file=$(mktemp "${installed_path}.XXXXXX") || {
		echo "Erreur : impossible de créer un fichier temporaire près de '$installed_path'." >&2
		return 1
	}

	if ! curl -fsSL --connect-timeout 10 --max-time 60 -o "$temp_file" "$script_url"; then
		rm -f -- "$temp_file"
		echo "Erreur : téléchargement de weather v$latest_version impossible." >&2
		return 1
	fi

	if ! grep -Fqx -- "VERSION=\"$latest_version\"" "$temp_file"; then
		rm -f -- "$temp_file"
		echo "Erreur : le script téléchargé ne correspond pas à la version $latest_version." >&2
		return 1
	fi

	if ! bash -n "$temp_file"; then
		rm -f -- "$temp_file"
		echo "Erreur : le script téléchargé contient une erreur de syntaxe." >&2
		return 1
	fi

	if ! chmod --reference="$installed_path" "$temp_file"; then
		rm -f -- "$temp_file"
		echo "Erreur : impossible de préserver les permissions de '$installed_path'." >&2
		return 1
	fi

	if ! mv -f -- "$temp_file" "$installed_path"; then
		rm -f -- "$temp_file"
		echo "Erreur : impossible de remplacer '$installed_path'. Vérifiez les permissions." >&2
		return 1
	fi

	echo "weather a été mis à jour vers v$latest_version."
	echo "Fichier remplacé : $installed_path"
}
# Fonction d'affichage de l'aide
show_help() {
	echo ""
	echo "Usage: weather <nom_de_ville> [pays_ou_region] [options]"
	echo ""
	echo "Affiche la météo actuelle pour la ville spécifiée."
	echo "Sans argument, réutilise la dernière ville consultée si elle existe."
	echo ""
	echo "Exemples :"
	echo "  weather Laval"
	echo "  weather \"Laval France\""
	echo "  weather \"Trois-rivières Québec Canada\""
	echo "  weather Paris --json"
	echo ""
	echo "Options :"
	echo "  --json       Affiche le résultat brut au format JSON"
	echo "  -u, --update Met à jour weather vers la dernière version publiée"
	echo "  -h, --help   Affiche ce message d'aide"
	echo "  -v, --version Affiche la version du script"
	echo ""
}
# Fonction qui affiche la version courante
show_version() {
	local latest_version
	local version_message

	echo ""
	if ! latest_version=$(check_latest_version); then
		echo "weather v$VERSION — Impossible de vérifier la dernière version (connexion indisponible)." >&2
		echo ""
		return 0
	fi

	if ! is_valid_version "$latest_version"; then
		echo "weather v$VERSION — Erreur : numéro de version distant invalide : '$latest_version'." >&2
		echo ""
		return 1
	elif version_is_newer "$latest_version" "$VERSION"; then
		version_message="Une nouvelle version (v$latest_version) est disponible."
	else
		version_message="Vous utilisez la dernière version disponible."
	fi
	echo "weather v$VERSION — ${version_message}"
	echo ""
}
# Fonction de vérification des dépendances
check_command() {
	if ! command -v "$1" &>/dev/null; then
		echo "Erreur : La commande '$1' est requise mais n'est pas installée." >&2
		echo "Installe-la avec : sudo apt install $1" >&2
		exit 1
	fi
}
# Vérification de la dernière version disponible
check_latest_version() {
	curl -fsSL --connect-timeout 10 --max-time 30 "$VERSION_URL"
}
# Fonction de géocodage intelligente et tolérante
get_coordinates() {
	local QUERY="$1"

	local FIRST_WORD ENCODED_FIRST GEO_RESPONSE RESULTS_COUNT

	FIRST_WORD=$(echo "$QUERY" | awk '{print $1}')
	ENCODED_FIRST=$(jq -rn --arg x "$FIRST_WORD" '$x | @uri')

	local GEO_URL="https://geocoding-api.open-meteo.com/v1/search?name=${ENCODED_FIRST}&count=20&language=fr&format=json"
	GEO_RESPONSE=$(curl -s "$GEO_URL")

	RESULTS_COUNT=$(echo "$GEO_RESPONSE" | jq -r '.results | length // 0' 2>/dev/null)

	if ! [[ "$RESULTS_COUNT" =~ ^[0-9]+$ ]] || [ "$RESULTS_COUNT" -eq 0 ]; then
		echo "Erreur : Impossible de trouver la localité '$QUERY'." >&2
		return 1
	fi

	local INDEX=-1
	local QUERY_LOWER NUM_WORDS C_NAME A_NAME COUNTRY_NAME

	QUERY_LOWER=$(echo "$QUERY" | tr '[:upper:]' '[:lower:]')
	NUM_WORDS=$(echo "$QUERY" | wc -w)

	if [ "$NUM_WORDS" -eq 1 ]; then
		INDEX=0
	else
		for ((i = 0; i < RESULTS_COUNT; i++)); do
			C_NAME=$(echo "$GEO_RESPONSE" | jq -r ".results[$i].name // \"\"" | tr '[:upper:]' '[:lower:]')
			A_NAME=$(echo "$GEO_RESPONSE" | jq -r ".results[$i].admin1 // \"\"" | tr '[:upper:]' '[:lower:]')
			COUNTRY_NAME=$(echo "$GEO_RESPONSE" | jq -r ".results[$i].country // \"\"" | tr '[:upper:]' '[:lower:]')

			if [[ "$QUERY_LOWER" == *"$C_NAME"* ]] && { [[ "$QUERY_LOWER" == *"$COUNTRY_NAME"* ]] || [[ "$QUERY_LOWER" == *"$A_NAME"* ]] || [ -z "$COUNTRY_NAME" ]; }; then
				INDEX=$i
				break
			fi
		done

		if [ "$INDEX" -eq -1 ]; then
			INDEX=0
		fi
	fi

	LAT=$(echo "$GEO_RESPONSE" | jq -r ".results[$INDEX].latitude")
	LON=$(echo "$GEO_RESPONSE" | jq -r ".results[$INDEX].longitude")
	MATCHED_NAME=$(echo "$GEO_RESPONSE" | jq -r ".results[$INDEX].name")
	REGION=$(echo "$GEO_RESPONSE" | jq -r ".results[$INDEX].admin1 // \"\"")
	COUNTRY=$(echo "$GEO_RESPONSE" | jq -r ".results[$INDEX].country // \"\"")
	COUNTRY_CODE=$(echo "$GEO_RESPONSE" | jq -r ".results[$INDEX].country_code // \"\"")
}
# Convertit un code pays ISO 3166-1 alpha-2 en emoji drapeau
country_code_to_flag() {
	local code="${1:-}"
	if [[ "$code" =~ ^[A-Za-z]{2}$ ]]; then
		printf '%s' "${code^^}"
	fi
}

# Convertit une direction en degrés (origine du vent) en libellé lisible
wind_direction_description() {
	local degrees="$1"
	local index opposite_index
	local cardinal opposite
	local origin_prefix destination_article
	local -a cardinals=(nord nord-est est sud-est sud sud-ouest ouest nord-ouest)

	if ! [[ "$degrees" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
		return 1
	fi

	index=$(LC_ALL=C awk -v degrees="$degrees" 'BEGIN { printf "%d", int((degrees + 22.5) / 45) % 8 }')
	opposite_index=$(((index + 4) % 8))
	cardinal="${cardinals[index]}"
	opposite="${cardinals[opposite_index]}"

	case "$cardinal" in
	est | ouest) origin_prefix="d'" ;;
	*) origin_prefix="du " ;;
	esac

	case "$opposite" in
	est | ouest) destination_article="vers l'" ;;
	*) destination_article="vers le " ;;
	esac

	printf 'vent %s%s, soufflant %s%s' "$origin_prefix" "$cardinal" "$destination_article" "$opposite"
}

# Formate une date ISO (AAAA-MM-JJ) en français, sans dépendre de la locale installée
format_french_date() {
	local iso_date="${1:-}"
	local year month day weekday day_label
	local -a weekdays=(dimanche lundi mardi mercredi jeudi vendredi samedi)
	local -a months=(janvier février mars avril mai juin juillet août septembre octobre novembre décembre)

	if ! [[ "$iso_date" =~ ^([0-9]{4})-([0-9]{2})-([0-9]{2})$ ]]; then
		return 1
	fi

	year="${BASH_REMATCH[1]}"
	month=$((10#${BASH_REMATCH[2]}))
	day=$((10#${BASH_REMATCH[3]}))

	weekday=$(date -d "$iso_date" +%u) || return 1
	day_label=$day
	((day == 1)) && day_label="1er"

	printf '%s %s %s %s' "${weekdays[weekday % 7]}" "$day_label" "${months[month - 1]}" "$year"
}

# Formate la phase lunaire (fraction 0..1) en icône, libellé et illumination approximative
format_moon_phase() {
	local frac="${1:-}"
	local icon label pct

	if ! [[ "$frac" =~ ^(0(\.[0-9]+)?|\.[0-9]+|1(\.0+)?)$ ]]; then
		printf '%s' "❓ Indisponible"
		return 0
	fi

	IFS=$'\t' read -r icon label pct < <(LC_ALL=C awk -v f="$frac" '
		BEGIN {
			# Normalise dans [0, 1)
			f = f % 1
			if (f < 0) f += 1

			# Illumination approximative en % (0% à nouvelle lune, 100% à pleine lune)
			pi = 3.141592653589793
			illum = int(0.5 * (1.0 - cos(2.0 * pi * f)) * 100.0 + 0.5)

			# 8 octants centrés autour de 0, 0.125, 0.25, ...
			idx = int(((f + 0.0625) * 8.0)) % 8

			if (idx == 0)      { icon = "🌑"; label = "Nouvelle lune" }
			else if (idx == 1) { icon = "🌒"; label = "Premier croissant" }
			else if (idx == 2) { icon = "🌓"; label = "Premier quartier" }
			else if (idx == 3) { icon = "🌔"; label = "Gibbeuse croissante" }
			else if (idx == 4) { icon = "🌕"; label = "Pleine lune" }
			else if (idx == 5) { icon = "🌖"; label = "Gibbeuse décroissante" }
			else if (idx == 6) { icon = "🌗"; label = "Dernier quartier" }
			else               { icon = "🌘"; label = "Dernier croissant" }

			printf "%s\t%s\t%d\n", icon, label, illum
		}')

	if [[ -z "${icon:-}" || -z "${label:-}" || ! "${pct:-}" =~ ^[0-9]+$ ]]; then
		printf '%s' "❓ Indisponible"
		return 0
	fi

	printf '%s %s (illumination ~%s%%)' "$icon" "$label" "$pct"
}

# Formate un lever ou coucher de lune ; si absent aujourd'hui, indique le prochain le lendemain
format_moon_event() {
	local today_iso="$1"
	local next_iso="$2"
	local label="$3"
	local event_time next_time

	if [[ -n "$today_iso" ]]; then
		if ! event_time=$(date -d "$today_iso" "+%H:%M" 2>/dev/null); then
			printf '—'
			return 0
		fi
		printf '%s' "$event_time"
		return 0
	fi

	if [[ -n "$next_iso" ]]; then
		if ! next_time=$(date -d "$next_iso" "+%H:%M" 2>/dev/null); then
			printf 'indisponible'
			return 0
		fi
		printf 'prochain %s demain à %s' "$label" "$next_time"
		return 0
	fi

	printf 'indisponible'
}

# Fonction pour traduire le weather_code WMO
get_weather_description() {
	case "$1" in
	0) echo "☀️ Ciel dégagé" ;;
	1) echo "🌤️ Principalement dégagé" ;;
	2) echo "⛅ Partiellement nuageux" ;;
	3) echo "☁️ Couvert" ;;
	45 | 48) echo "🌫️ Brouillard" ;;
	51 | 53 | 55) echo "🌦️ Bruine" ;;
	56 | 57) echo "🧊 Bruine verglaçante" ;;
	61) echo "🌧️ Pluie légère" ;;
	63) echo "🌧️ Pluie modérée" ;;
	65) echo "🌧️☔ Pluie forte" ;;
	66 | 67) echo "🧊🌧️ Pluie verglaçante" ;;
	71) echo "🌨️ Neige légère" ;;
	73) echo "❄️ Neige modérée" ;;
	75) echo "❄️❄️ Neige forte" ;;
	77) echo "🌨️ Grains de neige" ;;
	80 | 81 | 82) echo "🌦️ Averses de pluie" ;;
	85 | 86) echo "🌨️ Averses de neige" ;;
	95) echo "⛈️ Orage" ;;
	96 | 99) echo "⛈️🧊 Orage avec grêle" ;;
	*) echo "❓ Inconnu (code $1)" ;;
	esac
}

# Indique si un code météo WMO correspond à des précipitations liquides
is_rain_code() {
	case "$1" in
	51 | 53 | 55 | 56 | 57 | 61 | 63 | 65 | 66 | 67 | 80 | 81 | 82 | 95 | 96 | 99) return 0 ;;
	*) return 1 ;;
	esac
}

# Indique si un code météo WMO correspond à de la neige
is_snow_code() {
	case "$1" in
	71 | 73 | 75 | 77 | 85 | 86) return 0 ;;
	*) return 1 ;;
	esac
}

# Extrait une valeur de la réponse JSON avec jq
json_get() {
	jq -r "$1" <<<"$RESPONSE"
}

# Calcule la tendance de pression sur 3 h et 6 h
calculate_pressure_trend() {
	local current_time="$1"
	local current_pressure="$2"
	local pressure_unit="$3"
	local current_epoch
	local target_epoch
	local timestamp_epoch
	local distance
	local best_distance
	local best_pressure
	local pressure
	local index
	local period
	local delta_3h="indisponible"
	local delta_6h="indisponible"
	local arrow="?"
	local -a hourly_times hourly_pressures

	if ! [[ "$current_pressure" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
		return 1
	fi

	current_epoch=$(date -u -d "$current_time" +%s) || return 1
	mapfile -t hourly_times < <(json_get '.hourly.time[]?')
	mapfile -t hourly_pressures < <(json_get '.hourly.pressure_msl[]?')

	if ((${#hourly_times[@]} != ${#hourly_pressures[@]})); then
		return 1
	fi

	for period in 3 6; do
		target_epoch=$((current_epoch - period * 3600))
		best_distance=2147483647
		best_pressure=""

		for ((index = 0; index < ${#hourly_times[@]}; index++)); do
			pressure="${hourly_pressures[index]}"
			if ! [[ "$pressure" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
				continue
			fi

			timestamp_epoch=$(date -u -d "${hourly_times[index]}" +%s 2>/dev/null) || continue
			distance=$((timestamp_epoch - target_epoch))
			((distance < 0)) && distance=$((-distance))

			if ((distance < best_distance)); then
				best_distance=$distance
				best_pressure=$pressure
			fi
		done

		if ((best_distance > 1800)) || [[ -z "$best_pressure" ]]; then
			continue
		fi

		if [[ "$period" == 3 ]]; then
			delta_3h=$(LC_ALL=C awk -v current="$current_pressure" -v previous="$best_pressure" 'BEGIN { printf "%+.1f", current - previous }')
		else
			delta_6h=$(LC_ALL=C awk -v current="$current_pressure" -v previous="$best_pressure" 'BEGIN { printf "%+.1f", current - previous }')
		fi
	done

	if [[ "$delta_3h" != "indisponible" ]]; then
		arrow=$(LC_ALL=C awk -v delta="$delta_3h" 'BEGIN { if (delta > 0) print "↗"; else if (delta < 0) print "↘"; else print "→" }')
	elif [[ "$delta_6h" != "indisponible" ]]; then
		arrow=$(LC_ALL=C awk -v delta="$delta_6h" 'BEGIN { if (delta > 0) print "↗"; else if (delta < 0) print "↘"; else print "→" }')
	fi

	printf '%s (%s %s / 3h, %s %s / 6h)' "$arrow" "$delta_3h" "$pressure_unit" "$delta_6h" "$pressure_unit"
}

# Extraction des données pour l'affichage classique
get_weather_data() {
	CURRENT_TIME=$(json_get '.current.time')
	CURRENT_DATE="${CURRENT_TIME%%T*}"
	DATE_FR=$(format_french_date "$CURRENT_DATE") || DATE_FR="$CURRENT_DATE"
	TODAY_INDEX=$(jq -r --arg current_date "$CURRENT_DATE" '.daily.time | index($current_date) // empty' <<<"$RESPONSE")
	if ! [[ "$TODAY_INDEX" =~ ^[0-9]+$ ]]; then
		echo "Erreur : impossible de trouver les données météo pour aujourd'hui." >&2
		return 1
	fi

	TEMP=$(json_get '.current.temperature_2m')
	TEMP_MAX=$(json_get ".daily.temperature_2m_max[$TODAY_INDEX]")
	TEMP_MIN=$(json_get ".daily.temperature_2m_min[$TODAY_INDEX]")

	SUNRISE_ISO=$(json_get ".daily.sunrise[$TODAY_INDEX]")
	SUNSET_ISO=$(json_get ".daily.sunset[$TODAY_INDEX]")
	SUNRISE=$(date -d "$SUNRISE_ISO" "+%H:%M")
	SUNSET=$(date -d "$SUNSET_ISO" "+%H:%M")
	SUNRISE_SEC=$(date -d "$SUNRISE_ISO" +%s)
	SUNSET_SEC=$(date -d "$SUNSET_ISO" +%s)

	MOON_PHASE_RAW=$(json_get ".daily.moon_phase[$TODAY_INDEX] // empty")
	MOON_PHASE=$(format_moon_phase "$MOON_PHASE_RAW")

	MOONRISE_ISO=$(json_get ".daily.moonrise[$TODAY_INDEX] // empty")
	MOONSET_ISO=$(json_get ".daily.moonset[$TODAY_INDEX] // empty")
	NEXT_INDEX=$((TODAY_INDEX + 1))
	MOONRISE_NEXT_ISO=$(json_get ".daily.moonrise[$NEXT_INDEX] // empty")
	MOONSET_NEXT_ISO=$(json_get ".daily.moonset[$NEXT_INDEX] // empty")
	MOONRISE=$(format_moon_event "$MOONRISE_ISO" "$MOONRISE_NEXT_ISO" "lever")
	MOONSET=$(format_moon_event "$MOONSET_ISO" "$MOONSET_NEXT_ISO" "coucher")
	MOON_EVENTS_TWO_LINES=false
	if [[ -z "$MOONRISE_ISO" || -z "$MOONSET_ISO" ]]; then
		MOON_EVENTS_TWO_LINES=true
	fi

	DAYLIGHT_SEC=$((SUNSET_SEC - SUNRISE_SEC))

	DAYLIGHT_H=$((DAYLIGHT_SEC / 3600))
	DAYLIGHT_M=$(((DAYLIGHT_SEC % 3600) / 60))

	DAYLIGHT_DURATION=$(printf "%dh %02dmin" "$DAYLIGHT_H" "$DAYLIGHT_M")

	DAYLIGHT_TREND=""
	YESTERDAY_INDEX=$((TODAY_INDEX - 1))
	if ((YESTERDAY_INDEX >= 0)); then
		YESTERDAY_SUNRISE_ISO=$(json_get ".daily.sunrise[$YESTERDAY_INDEX] // empty")
		YESTERDAY_SUNSET_ISO=$(json_get ".daily.sunset[$YESTERDAY_INDEX] // empty")
		if [[ -n "$YESTERDAY_SUNRISE_ISO" && -n "$YESTERDAY_SUNSET_ISO" ]] &&
			YESTERDAY_SUNRISE_SEC=$(date -d "$YESTERDAY_SUNRISE_ISO" +%s 2>/dev/null) &&
			YESTERDAY_SUNSET_SEC=$(date -d "$YESTERDAY_SUNSET_ISO" +%s 2>/dev/null); then
			YESTERDAY_DAYLIGHT_SEC=$((YESTERDAY_SUNSET_SEC - YESTERDAY_SUNRISE_SEC))
			DAYLIGHT_DIFF_MIN=$(((DAYLIGHT_SEC - YESTERDAY_DAYLIGHT_SEC) / 60))
			if ((DAYLIGHT_DIFF_MIN > 0)); then
				DAYLIGHT_TREND="(↗ ${DAYLIGHT_DIFF_MIN} mn de plus qu'hier)"
			elif ((DAYLIGHT_DIFF_MIN < 0)); then
				DAYLIGHT_TREND="(↘ $((-DAYLIGHT_DIFF_MIN)) mn de moins qu'hier)"
			else
				DAYLIGHT_TREND="(→ 0 mn comme hier)"
			fi
		fi
	fi

	APPARENT=$(json_get '.current.apparent_temperature')
	TEMP_UNIT=$(json_get '.current_units.temperature_2m')

	HUMIDITY=$(json_get '.current.relative_humidity_2m')
	HUM_UNIT=$(json_get '.current_units.relative_humidity_2m')

	WIND=$(json_get '.current.wind_speed_10m')
	WIND_UNIT=$(json_get '.current_units.wind_speed_10m')
	WIND_DIRECTION=$(json_get '.current.wind_direction_10m // empty')
	WIND_DIRECTION_TEXT=""
	if ! WIND_DIRECTION_TEXT=$(wind_direction_description "$WIND_DIRECTION"); then
		WIND_DIRECTION_TEXT=""
	fi
	WIND_GUSTS=$(json_get '.current.wind_gusts_10m // empty')
	WIND_GUSTS_UNIT=$(json_get '.current_units.wind_gusts_10m // empty')
	WIND_GUSTS_UNIT="${WIND_GUSTS_UNIT:-$WIND_UNIT}"
	WIND_DISPLAY="💨 ${WIND} ${WIND_UNIT}"
	if [[ "$WIND" =~ ^0+([.]0+)?$ ]]; then
		# Vent nul : la direction n'a pas de sens, seules les rafales non nulles restent utiles
		if [[ "$WIND_GUSTS" =~ ^[0-9]+([.][0-9]+)?$ ]] && ! [[ "$WIND_GUSTS" =~ ^0+([.]0+)?$ ]]; then
			WIND_DISPLAY+=" (calme, rafales ${WIND_GUSTS} ${WIND_GUSTS_UNIT})"
		else
			WIND_DISPLAY+=" (calme)"
		fi
	else
		[[ -n "$WIND_DIRECTION_TEXT" ]] && WIND_DISPLAY+=" ${WIND_DIRECTION_TEXT}"
		if [[ "$WIND_GUSTS" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
			WIND_DISPLAY+=" (rafales ${WIND_GUSTS} ${WIND_GUSTS_UNIT})"
		fi
	fi

	PRESSURE=$(json_get '.current.pressure_msl')
	PRESS_UNIT=$(json_get '.current_units.pressure_msl')
	if [[ "$PRESS_UNIT" == "hPa" ]]; then
		PRESS_UNIT="mbar"
	fi
	PRESSURE_TREND=$(calculate_pressure_trend "$CURRENT_TIME" "$PRESSURE" "$PRESS_UNIT") || PRESSURE_TREND="tendance indisponible"

	CODE=$(json_get '.current.weather_code')
	CONDITION=$(get_weather_description "$CODE")

	# Précipitations : pluie (mm) et neige (cm), intensité actuelle et cumul du jour
	CURRENT_PRECIPITATION_INTERVAL=$(json_get '.current.interval // 3600')
	CURRENT_RAIN=$(json_get '.current.rain // 0')
	RAIN_RATE_MMH=$(LC_ALL=C awk -v value="$CURRENT_RAIN" -v interval="$CURRENT_PRECIPITATION_INTERVAL" 'BEGIN { if (interval > 0) printf "%.1f", value * 3600 / interval; else printf "%.1f", 0 }')
	RAIN_TOTAL_MM=$(json_get ".daily.rain_sum[$TODAY_INDEX] // 0")
	RAIN_FALLEN=$(jq -r --arg date "$CURRENT_DATE" --arg hour "${CURRENT_TIME:0:13}" '
		[ .hourly.time as $times
		| .hourly.rain as $values
		| range(0; ($times | length)) as $i
		| select(($times[$i] | startswith($date + "T")) and (($times[$i] | .[0:13]) <= $hour))
		| ($values[$i] // 0)
		] | add // 0
	' <<<"$RESPONSE")
	RAIN_FALLEN_MM=$(LC_ALL=C awk -v value="$RAIN_FALLEN" 'BEGIN { printf "%.1f", value }')
	RAIN_EXPECTED_MM=$(LC_ALL=C awk -v total="$RAIN_TOTAL_MM" -v fallen="$RAIN_FALLEN" 'BEGIN { expected = total - fallen; if (expected < 0) expected = 0; printf "%.1f", expected }')
	RAIN_VISIBLE=false
	if is_rain_code "$CODE"; then
		RAIN_VISIBLE=true
	elif awk -v current="$CURRENT_RAIN" -v fallen="$RAIN_FALLEN" 'BEGIN { exit !((current + 0 > 0) || (fallen + 0 > 0)) }'; then
		RAIN_VISIBLE=true
	fi

	CURRENT_SNOWFALL=$(json_get '.current.snowfall // 0')
	SNOW_RATE_CMH=$(LC_ALL=C awk -v value="$CURRENT_SNOWFALL" -v interval="$CURRENT_PRECIPITATION_INTERVAL" 'BEGIN { if (interval > 0) printf "%.1f", value * 3600 / interval; else printf "%.1f", 0 }')
	SNOW_TOTAL_CM=$(json_get ".daily.snowfall_sum[$TODAY_INDEX] // 0")
	SNOW_FALLEN=$(jq -r --arg date "$CURRENT_DATE" --arg hour "${CURRENT_TIME:0:13}" '
		[ .hourly.time as $times
		| .hourly.snowfall as $values
		| range(0; ($times | length)) as $i
		| select(($times[$i] | startswith($date + "T")) and (($times[$i] | .[0:13]) <= $hour))
		| ($values[$i] // 0)
		] | add // 0
	' <<<"$RESPONSE")
	SNOW_FALLEN_CM=$(LC_ALL=C awk -v value="$SNOW_FALLEN" 'BEGIN { printf "%.1f", value }')
	SNOW_EXPECTED_CM=$(LC_ALL=C awk -v total="$SNOW_TOTAL_CM" -v fallen="$SNOW_FALLEN" 'BEGIN { expected = total - fallen; if (expected < 0) expected = 0; printf "%.1f", expected }')
	SNOW_VISIBLE=false
	if is_snow_code "$CODE"; then
		SNOW_VISIBLE=true
	elif awk -v current="$CURRENT_SNOWFALL" -v fallen="$SNOW_FALLEN" 'BEGIN { exit !((current + 0 > 0) || (fallen + 0 > 0)) }'; then
		SNOW_VISIBLE=true
	fi

	LOCATION_STR="$MATCHED_NAME"
	[ -n "$REGION" ] && LOCATION_STR="$LOCATION_STR, $REGION"
	COUNTRY_FLAG=$(country_code_to_flag "$COUNTRY_CODE")
	[ -n "$COUNTRY" ] && LOCATION_STR="$LOCATION_STR, $COUNTRY ${COUNTRY_FLAG:+$COUNTRY_FLAG}"
	# Extraction du fuseau horaire renvoyé par l'API (ex: America/Toronto)
	API_TZ=$(json_get '.timezone // "UTC"')
	# Extraction et mise en forme des dates/heures
	LOCAL_TIME=$(date +"%Y-%m-%d %H:%M")
	# Heure exacte du lieu calculée via son fuseau horaire
	DEST_TIME=$(TZ="$API_TZ" date +"%Y-%m-%d %H:%M")
}

# Fonction pour construire la requête API
build_api_url() {
	local current_metrics="$1"
	local hourly_metrics="$2"
	local daily_metrics="$3"
	local API_URL="https://api.open-meteo.com/v1/forecast"
	API_URL+="?latitude=${LAT}&longitude=${LON}"
	API_URL+="&current=${current_metrics}"
	API_URL+="&hourly=${hourly_metrics}"
	API_URL+="&daily=${daily_metrics}"
	API_URL+="&timezone=auto&past_days=1&forecast_days=2"
	echo "$API_URL"
}

# Fonction de requête api open-meteo.com
fetch_weather() {
	local current_metrics="temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,pressure_msl,precipitation,rain,snowfall"
	local hourly_metrics="pressure_msl,precipitation,rain,snowfall"
	local daily_metrics="temperature_2m_max,temperature_2m_min,sunrise,sunset,moon_phase,moonrise,moonset,precipitation_sum,rain_sum,snowfall_sum"
	local API_URL
	API_URL=$(build_api_url "$current_metrics" "$hourly_metrics" "$daily_metrics")
	RESPONSE=$(curl -fsSL "$API_URL")

	if [ -z "$RESPONSE" ]; then
		echo "Erreur : Impossible de contacter l'API Open-Meteo." >&2
		exit 1
	fi
	# Vérification que la réponse reçue est bien un JSON valide
	if ! echo "$RESPONSE" | jq empty 2>/dev/null; then
		echo "Erreur : La réponse de l'API n'est pas un JSON valide." >&2
		exit 1
	fi
}

# Affiche un séparateur de section, ou une ligne vide si le caractère est vide
print_rule() {
	# Caractère du séparateur et largeur ; un caractère vide demande une ligne vide
	local sign="${1:-}"
	local width="${2:-}"
	local line

	# Caractère vide : afficher simplement un saut de ligne
	if [[ -z "$sign" ]]; then
		printf '\n'
		return 0
	fi

	# Un séparateur nécessite une largeur numérique strictement positive
	if ! [[ "$width" =~ ^[0-9]+$ ]] || ((width == 0)); then
		return 1
	fi

	# Construit une chaîne d'espaces de la largeur voulue, puis remplace chaque espace par le caractère
	printf -v line '%*s' "$width" ''
	printf '%s\n' "${line// /$sign}"
}

# Affiche une ligne centrée par rapport à la largeur donnée
print_centered_line() {
	local text="$1"
	local width="$2"
	local text_width padding

	text_width=$(printf '%s\n' "$text" | wc -L)
	padding=$(((width - text_width) / 2))
	((padding < 0)) && padding=0
	printf '%*s%s\n' "$padding" "" "$text"
}

# Affiche une ligne alignée en tenant compte des caractères UTF-8
print_aligned_line() {
	local label="$1"
	local value="$2"
	local padding

	# Longueur du plus long libellé (« Pression atmosphérique ») pour aligner les « : »
	padding=$((22 - ${#label}))
	# ${#label} compte les caractères (accents inclus) et le padding ne devient jamais négatif
	((padding < 0)) && padding=0
	printf ' %s%*s : %s\n' "$label" "$padding" "" "$value"
}

# Affiche l'en-tête : titre, date, ville et coordonnées
display_header() {
	local rule_width="$1"

	print_centered_line "Météo actuelle" "$rule_width"
	echo ""
	print_centered_line "${DATE_FR}" "$rule_width"
	echo ""
	print_centered_line "${LOCATION_STR}" "$rule_width"
	print_centered_line "Latitude : ${LAT}  |  Longitude : ${LON}" "$rule_width"
}

# Affiche l'heure locale et l'heure du lieu
display_time() {
	print_aligned_line "Heure locale" "$LOCAL_TIME"
	print_aligned_line "Heure à ${MATCHED_NAME}" "$DEST_TIME"
}

# Affiche les informations du soleil
display_sun() {
	print_aligned_line "Lever du soleil" "🌅 ${SUNRISE}"
	print_aligned_line "Coucher du soleil" "🌇 ${SUNSET}"
	print_aligned_line "Durée du jour" "${DAYLIGHT_DURATION}${DAYLIGHT_TREND:+ ${DAYLIGHT_TREND}}"
}

# Affiche les informations de la lune
display_moon() {
	print_aligned_line "Phase lunaire" "${MOON_PHASE}"
	if [[ "$MOON_EVENTS_TWO_LINES" == true ]]; then
		print_aligned_line "Lever de lune" "🌙 ${MOONRISE}"
		print_aligned_line "Coucher de lune" "🌙 ${MOONSET}"
	else
		print_aligned_line "Lever / Coucher lune" "🌙 ${MOONRISE} / ${MOONSET}"
	fi
}

# Affiche les informations de température
display_temperature() {
	print_aligned_line "Température" "🌡️ ${TEMP} ${TEMP_UNIT} (Ressenti ${APPARENT} ${TEMP_UNIT})"
	echo " Maximum : ▲ ${TEMP_MAX} ${TEMP_UNIT}  Minimum : ▼ ${TEMP_MIN} ${TEMP_UNIT}"
}

# Affiche les conditions, l'humidité, le vent et la pression
display_conditions() {
	local wind_line="$1"

	print_aligned_line "Conditions" "${CONDITION}"
	if [[ "$RAIN_VISIBLE" == true ]]; then
		print_aligned_line "Pluie" "🌧️ ${RAIN_RATE_MMH} mm/h"
		print_aligned_line "Cumul de pluie" "${RAIN_FALLEN_MM} mm déjà tombés · ${RAIN_EXPECTED_MM} mm attendus d'ici minuit"
	fi
	if [[ "$SNOW_VISIBLE" == true ]]; then
		print_aligned_line "Neige" "❄️ ${SNOW_RATE_CMH} cm/h"
		print_aligned_line "Cumul de neige" "${SNOW_FALLEN_CM} cm déjà tombés · ${SNOW_EXPECTED_CM} cm attendus d'ici minuit"
	fi
	print_aligned_line "Humidité" "💧 ${HUMIDITY} ${HUM_UNIT}"
	printf '%s\n' "$wind_line"
	print_aligned_line "Pression atmosphérique" "⏲️ ${PRESSURE} ${PRESS_UNIT} ${PRESSURE_TREND}"
}

# Fonction d'affichage de la météo
display_weather() {
	local wind_line rule_width
	# Caractère du cadre : ligne double Unicode (U+2550), à ne pas confondre avec « = »
	local frame_char="═"
	# Caractère des séparateurs de section : ligne simple Unicode (U+2500), à ne pas confondre avec « - »
	local section_char="─"

	wind_line=$(print_aligned_line "Vent" "$WIND_DISPLAY")
	rule_width=$(printf '%s\n' "$wind_line" | wc -L)
	((rule_width < 80)) && rule_width=80

	print_rule "$frame_char" "$rule_width"
	display_header "$rule_width"
	print_rule "$frame_char" "$rule_width"
	display_time
	print_rule "$section_char" "$rule_width"
	display_sun
	print_rule ""
	display_moon
	print_rule "$section_char" "$rule_width"
	display_temperature
	print_rule "$section_char" "$rule_width"
	display_conditions "$wind_line"
	print_rule "$frame_char" "$rule_width"
}

# Mémorise la dernière ville consultée ; un échec d'écriture n'interrompt pas
# l'affichage météo
save_last_city() {
	local city="$1"
	local config_dir
	config_dir=$(dirname -- "$LAST_CITY_FILE")

	if ! mkdir -p -- "$config_dir"; then
		echo "Avertissement : impossible de créer le dossier de configuration '$config_dir'." >&2
		return 1
	fi

	if ! printf '%s\n' "$city" >"$LAST_CITY_FILE"; then
		echo "Avertissement : impossible d'enregistrer la dernière ville dans '$LAST_CITY_FILE'." >&2
		return 1
	fi
}

# Lit la dernière ville consultée ; échoue si le fichier est absent, vide ou
# corrompu
get_last_city() {
	local city

	if [[ ! -f "$LAST_CITY_FILE" ]]; then
		return 1
	fi

	# $(<...) retire les sauts de ligne finaux ; on retire ensuite les espaces
	# de début et de fin
	city=$(<"$LAST_CITY_FILE")
	city="${city#"${city%%[![:space:]]*}"}"
	city="${city%"${city##*[![:space:]]}"}"

	# Fichier vide ou contenant plusieurs lignes : pas de ville mémorisée
	if [[ -z "$city" || "$city" == *$'\n'* ]]; then
		return 1
	fi

	LAST_CITY="$city"
}

# Analyse les options de la ligne de commande
parse_args() {
	# Analyse des options
	RAW_JSON=false
	UPDATE=false
	ARGS=()

	for arg in "$@"; do
		case "$arg" in
		--json)
			RAW_JSON=true
			;;
		-u | --update)
			UPDATE=true
			;;
		-h | --help)
			show_help
			exit 0
			;;
		-v | --version)
			show_version
			exit 0
			;;
		-*)
			echo "Erreur : option inconnue '$arg'"
			echo "Utilisez --help pour afficher l'aide."
			exit 1
			;;
		*)
			ARGS+=("$arg")
			;;
		esac
	done
}

# Gère la mise à jour et l'absence de ville avant la récupération de la météo
handle_update_or_help() {
	if [ "$UPDATE" = true ]; then
		if [ "${#ARGS[@]}" -ne 0 ]; then
			echo "Erreur : --update ne peut pas être combiné avec une ville." >&2
			exit 2
		fi
		check_command curl
		update
		exit $?
	fi
	# Vérification : si aucun nom de ville n'est fourni, utiliser la dernière
	# ville consultée si elle existe, sinon afficher l'aide et quitter
	if [ "${#ARGS[@]}" -eq 0 ]; then
		if get_last_city; then
			ARGS=("$LAST_CITY")
		else
			show_help
			exit 0
		fi
	fi
}

# Point d'entrée : orchestre l'analyse des options et l'affichage météo
main() {
	# Analyse des arguments et gestion des options particulières
	parse_args "$@"
	handle_update_or_help

	# Reconstruction de la chaîne de recherche de la ville à partir des arguments restants
	SEARCH_INPUT="${ARGS[*]}"
	# Vérification des dépendances
	check_command curl
	check_command jq
	# Exécution du géocodage
	get_coordinates "$SEARCH_INPUT" || exit 1
	# Mémorisation de la ville consultée pour le prochain appel sans argument
	save_last_city "$SEARCH_INPUT"
	# Récupération des données météo
	fetch_weather
	# Si l'option --json est présente, on affiche directement le JSON brut formaté
	if [ "$RAW_JSON" = true ]; then
		echo "$RESPONSE" | jq .
		exit 0
	fi
	# On initialise les données
	get_weather_data || exit 1
	# On affiche la météo
	display_weather
}
# --- Début du script ---
main "$@"
