#!/bin/zsh --no-rcs

####################################################################################################
#
# Crowdstrike Last Connected EA
#
####################################################################################################
#
# Description
#
#   Report the last Crowdstrike connection to the cloud.
#
#   Original EA: https://github.com/zoocoup/CrowdstikeEAsforJamfPro/blob/main/CrowdstrikeFalconv6LastEstablishedEA.sh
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

# Find falconctl
falconctl=$( /usr/bin/find /Applications -maxdepth 4 -iname "falconctl" -type f )

####################################################################################################
#
# Do The Thing
#
####################################################################################################

if [ "$falconctl" ];
then
	# Swap weird Unicode spaces (like the one before AM/PM) for normal spaces, then grab the date from "Established At:"
	test=$( "$falconctl" stats | LC_ALL=C /usr/bin/tr -c '[:print:]\n' ' ' | /usr/bin/awk '/Established At:/ && !/Last/ {print $3,$4,$5,$7,$8; exit}' )
	if [ -n "$test" ];
	then
		# Convert "Nov 4, 2026 11:20:13 AM" to Jamf-friendly 24hr date
		echo "<result>$( /bin/date -j -f "%b %d, %Y %I:%M:%S %p" "$test" "+%Y-%m-%d %H:%M:%S" )</result>"
	else
		echo "<result>1975-07-22 14:30:00</result>"
	fi
else
	echo "<result>Not Installed</result>"
fi