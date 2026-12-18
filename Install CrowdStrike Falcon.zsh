#!/bin/zsh --no-rcs

####################################################################################################
#
# Install CrowdStrike Falcon
#
####################################################################################################
#
# Description
#
#   Script to install CrowdStrike Falcon by downloading the sensor from the Falcon API.
#
####################################################################################################
#
# HISTORY
#
#   Version 1.0.0, 12.17.2026, Mike Fredette (@beatlemike)
#
####################################################################################################

####################################################################################################
#
# Global Variables
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Jamf Parameters
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

client_id="$4"                                                # CrowdStrike API Client ID
client_secret="$5"                                            # CrowdStrike API Client Secret

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# CrowdStrike Variables
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

falcon_app="/Applications/Falcon.app"
default_base_url="https://api.crowdstrike.com"

# Define which version we want to get. 0 means latest. 1 is N-1, 2 is N-2 and so on.
sensor_version="1"

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# User Variables
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Get the logged in user and their home folder
logged_in_user=$(/usr/bin/stat -f %Su /dev/console)
user_home=$(/usr/bin/dscl . -read "/Users/$logged_in_user" NFSHomeDirectory | /usr/bin/awk '{print $2}')

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

log_dir="$user_home/Library/Logs/ORG"
log_name="Install CrowdStrike Falcon $(/bin/date "+%Y-%m-%d %H.%M.%S").log"
logfile="$log_dir/$log_name"

####################################################################################################
#
# Functions
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Logs a timestamped message to terminal
logMe() {
	local msg="$1"
	local notimestamp="$2"

	if [[ -z "$msg" || -n "$notimestamp" ]]; then
		echo "$msg"
		[[ -n "$logfile" ]] && echo "$msg" >> "$logfile"
		return
	fi

	local ts
	ts=$(date "+%b %e %T")

	echo "$ts $msg"
	[[ -n "$logfile" ]] && echo "$ts $msg" >> "$logfile"
}

# Logs a success message
logSuccess() {
	logMe "✅ $1"
}

# Logs a warning message
logWarn() {
	logMe "⚠️ $1"
}

# Logs an error message
logError() {
	logMe "❌ $1"
}

# Logs the closing banner and exits with the given code
exitScript() {
	logMe ""
	logMe "================================================================" "banner"
	if [[ "$1" -eq 0 ]]; then
		logMe " ✅ Install CrowdStrike Falcon Complete" "banner"
	else
		logMe " ❌ Install CrowdStrike Falcon Failed ($1)" "banner"
	fi
	logMe "================================================================" "banner"

	exit "$1"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# CrowdStrike API
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Gets the CS API base URL for our tenant, falls back to the default
getBaseURL() {
	base_url=$( /usr/bin/curl -s -o /dev/null -w "%{redirect_url}" -X POST "$default_base_url/oauth2/token" -d "client_id=${client_id}&client_secret=${client_secret}" | /usr/bin/cut -d/ -f1-3 )
	[[ -z "$base_url" ]] && base_url="$default_base_url"
	logMe "CS API URL: $base_url"
}

# Requests a bearer token from the API
getBearerToken() {
	local response
	response=$( /usr/bin/curl -s -X POST "$base_url/oauth2/token" -H "accept: application/json" -H "Content-Type: application/x-www-form-urlencoded" -d "client_id=${client_id}&client_secret=${client_secret}" )
	bearer=$( /usr/bin/plutil -extract access_token raw -o - - <<< "$response" 2>/dev/null )

	if [[ -z "$bearer" ]]; then
		logError "Failed to get API token. Check API credentials."
		exitScript 1
	fi
	logSuccess "API token received"
}

# Looks up the sensor installer name and SHA256 hash
getSensorInfo() {
	local response
	response=$( /usr/bin/curl -s -X GET "$base_url/sensors/combined/installers/v1?sort=version%7Cdesc&offset=${sensor_version}&limit=1&filter=platform%3A%22mac%22" -H "accept: application/json" -H "authorization: Bearer ${bearer}" )
	sensor_name=$( /usr/bin/plutil -extract resources.0.name raw -o - - <<< "$response" 2>/dev/null )
	sensor_sha=$( /usr/bin/plutil -extract resources.0.sha256 raw -o - - <<< "$response" 2>/dev/null )

	if [[ -z "$sensor_name" || -z "$sensor_sha" ]]; then
		logError "Failed to retrieve sensor info"
		exitScript 1
	fi
	logSuccess "Sensor found: $sensor_name"
}

# Downloads the sensor installer, retries up to 10 times
downloadSensor() {
	local http_code
	for loop in {1..10}; do
		logMe "Download attempt: [$loop / 10]"
		http_code=$( /usr/bin/curl -s -o "/private/tmp/${sensor_name}" -w "%{http_code}" -H "authorization: Bearer ${bearer}" "$base_url/sensors/entities/download-installer/v1?id=${sensor_sha}" )
		if [[ "$http_code" == "200" ]]; then
			logSuccess "Sensor downloaded"
			return
		fi
	done

	logError "Sensor download failed (HTTP $http_code)"
	revokeBearerToken
	exitScript 1
}

# Invalidates the bearer token
revokeBearerToken() {
	if /usr/bin/curl -s -f -o /dev/null -X POST "$base_url/oauth2/revoke" -u "$client_id:$client_secret" -d "token=${bearer}"; then
		logSuccess "API token revoked"
	else
		logWarn "Failed to revoke API token"
	fi
}

####################################################################################################
#
# Do The Thing
#
####################################################################################################

/bin/mkdir -p "$log_dir"
/usr/sbin/chown -R "$logged_in_user" "$log_dir"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Begin Log
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "================================================================" "banner"
logMe " Install CrowdStrike Falcon" "banner"
logMe "================================================================" "banner"
logMe ""

logSuccess "Logged in user: $logged_in_user"
logSuccess "User home: $user_home"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Precheck
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Run Precheck" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

if [[ -d "$falcon_app" ]]; then
	logMe "CrowdStrike already installed. Nothing to do."
	exitScript 0
fi
logMe "CrowdStrike not installed"

if [[ -z "$client_id" || -z "$client_secret" ]]; then
	logError "API credentials missing from parameters 4 and 5"
	exitScript 1
fi
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Download Sensor
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Download Sensor" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

getBaseURL
getBearerToken
getSensorInfo
downloadSensor
revokeBearerToken
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Install
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Install" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

install_output=$( /usr/sbin/installer -target / -pkg "/private/tmp/${sensor_name}" 2>&1 )
install_result=$?
/bin/rm -f "/private/tmp/${sensor_name}"

if [[ $install_result -ne 0 || ! -d "$falcon_app" ]]; then
	logMe "$install_output"
	logError "Install failed (installer exit $install_result)"
	exitScript 1
fi
logSuccess "CrowdStrike Falcon installed"

####################################################################################################
#
# Exit
#
####################################################################################################

exitScript 0