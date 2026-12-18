#!/bin/zsh

####################################################################################################
#
# Crowdstrike Version
# Description: Displays version of CrowdStrike Falcon Sensor if installed.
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
# Default status message indicating that the agent is not installed
#
####################################################################################################

verCheck="Agent Not Installed"

####################################################################################################
#
# Check if Falcon is installed at the new location
#
####################################################################################################

if [[ -e /Applications/Falcon.app/Contents/MacOS/Falcon ]]; then
    # If installed, fetch the version
    verCheck=$(/Applications/Falcon.app/Contents/Resources/falconctl stats | awk '/version/ {print $2}')
else
    # Not Installed
    verCheck="Not Installed"
fi

####################################################################################################
#
# Report the result
#
####################################################################################################

echo "<result>$verCheck</result>"
