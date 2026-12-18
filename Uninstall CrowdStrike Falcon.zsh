#!/bin/zsh --no-rcs

####################################################################################################
#
# Uninstall CrowdStrike Falcon
#
####################################################################################################
#
# Description
#
#   Script to uninstall CrowdStrike Falcon using a maintenance token pulled from the Falcon API.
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
falconctl="$falcon_app/Contents/Resources/falconctl"
default_base_url="https://api.us-2.crowdstrike.com"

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
log_name="Uninstall CrowdStrike Falcon $(/bin/date "+%Y-%m-%d %H.%M.%S").log"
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
		logMe " ✅ Uninstall CrowdStrike Falcon Complete" "banner"
	else
		logMe " ❌ Uninstall CrowdStrike Falcon Failed ($1)" "banner"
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

# Pulls the uninstall token for this device
getUninstallToken() {
	local data="{\"audit_message\": \"Jamf Pro CrowdStrike uninstall script\", \"device_id\": \"$falcon_id\"}"
	local response
	response=$( /usr/bin/curl -s -X POST "$base_url/policy/combined/reveal-uninstall-token/v1" -H "accept: application/json" -H "Content-Type: application/json" -H "authorization: Bearer ${bearer}" -d "$data" )
	uninstall_token=$( /usr/bin/plutil -extract resources.0.uninstall_token raw -o - - <<< "$response" 2>/dev/null )

	if [[ -z "$uninstall_token" ]]; then
		logError "Failed to retrieve uninstall token"
		exitScript 1
	fi
	logSuccess "Uninstall token retrieved"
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
logMe " Uninstall CrowdStrike Falcon" "banner"
logMe "================================================================" "banner"
logMe ""

logSuccess "Logged in user: $logged_in_user"
logSuccess "User home: $user_home"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Preflight
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Run Precheck" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

if [[ ! -d "$falcon_app" ]]; then
	logMe "CrowdStrike not installed. Nothing to do."
	exitScript 0
fi
logMe "CrowdStrike detected"

if [[ -z "$client_id" || -z "$client_secret" ]]; then
	logError "API credentials missing from parameters 4 and 5"
	exitScript 1
fi

# Remove all - characters otherwise CS API shows erroneous results.
falcon_id=$( "$falconctl" stats | /usr/bin/grep "agentID:" | /usr/bin/awk '{ print $2 }' | /usr/bin/tr -d "-" )

if [[ -z "$falcon_id" ]]; then
	logError "Could not read agent ID from falconctl"
	exitScript 1
fi
logMe "Device ID: $falcon_id"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Get Uninstall Token
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Get Uninstall Token" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

getBaseURL
getBearerToken
getUninstallToken
revokeBearerToken
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Uninstall
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Uninstall" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

uninstall_output=$( "$falconctl" uninstall -t <<< "$uninstall_token" 2>&1 )
uninstall_result=$?
uninstall_output="${uninstall_output#Falcon Maintenance Token:}"

if [[ $uninstall_result -ne 0 || -d "$falcon_app" ]]; then
	logMe "$uninstall_output"
	logError "Uninstall failed (falconctl exit $uninstall_result)"
	exitScript 1
fi
logSuccess "CrowdStrike Falcon uninstalled"

####################################################################################################
#
# Exit
#
####################################################################################################

exitScript 0