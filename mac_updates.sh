#!/usr/bin/env bash

lastchange="26-12-28 v008 get mac-setup.env vars @mac_updates.sh"
echo "$lastchange"
# Daily Backup, Update MacOS, Apple Store Apps, Homebrew utilities.
# MIT LICENSE by Wilson Mar.
# WHY? With AI enabling so many security incidents, vendors need to patch more frequently.
# TODO: Secret Key rotation ($9.99/mo keysquid for github tokens)

# USAGE: To run this:
#    git clone https://github.com/wilsonmar/mac-setup/blob/main/mac_updates.sh
#    # No need to create a run folder.
#    chmod +x mac_updates.sh
#    ./mac_updates.sh

#### STAGE 0. Setup run conditions:
set -u

# Fallbacks, used only when ~/mac-setup.env is missing or does not set a variable:
FALLBACK_WIFI_IF="en0"
FALLBACK_TIME_MACHINE_EXT_DRIVE_NAME="Extreme SSD"
FALLBACK_USB_EXT_DRIVE_NAME="wdc6tb"

#### 

# POLICY: Prompt for sudo password only once at the start instead of halfway through the script.
echo -e "\n#### STAGE 1. Type password once at the start instead of halfway through the script:"
sudo -v || exit 1
# Keep sudo alive in & background until the script exits:
while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2>/dev/null &
   # The while true loop refreshes the cache every 60 seconds in the background (sudo -n true) 
   # so that long backups don't time out and re-prompt you.
   # kill -0 "$$" || exit automatically stops the background loop once the main script finishes.
   # cached sudo credentials 

# --- Example command: ---
# sudo rsync -a "$SOURCE" "$DEST"

####

echo -e "\n#### STAGE 2. Read variables from ~/mac-setup.env, using fallbacks when it is missing:"
MAC_SETUP_ENV="$HOME/mac-setup.env"
if [ -r "$MAC_SETUP_ENV" ]; then
  # shellcheck source=/dev/null
  . "$MAC_SETUP_ENV"
else
  echo "Note: $MAC_SETUP_ENV not found. Using fallback values."
fi
WIFI_IF="${WIFI_IF:-$FALLBACK_WIFI_IF}"
TIME_MACHINE_EXT_DRIVE_NAME="${TIME_MACHINE_EXT_DRIVE_NAME:-$FALLBACK_TIME_MACHINE_EXT_DRIVE_NAME}"
USB_EXT_DRIVE_NAME="${USB_EXT_DRIVE_NAME:-$FALLBACK_USB_EXT_DRIVE_NAME}"
echo "WIFI_IF=$WIFI_IF, TIME_MACHINE_EXT_DRIVE_NAME=$TIME_MACHINE_EXT_DRIVE_NAME, USB_EXT_DRIVE_NAME=$USB_EXT_DRIVE_NAME"


####

echo -e "\n#### STAGE 3. Ensure WiFi ${WIFI_IF} is NOT running to maybe disrupt files being backed up"
networksetup -setairportpower "$WIFI_IF" off
sleep 5

# echo -e "\n####  ? TODO: Use flock to stop apps running during backup:"

echo -e "\n#### STAGE 4. Ensure USB drive $TIME_MACHINE_EXT_DRIVE_NAME is mounted for Time Machine Backup:"
# Wait if external drive for backup is not plugged in:
diskutil info "/Volumes/$TIME_MACHINE_EXT_DRIVE_NAME" >/dev/null 2>&1 || { echo "Error: Drive $TIME_MACHINE_EXT_DRIVE_NAME not mounted! Run aborted." >&2; exit 1; }
until mount | grep -iq " on /Volumes/$TIME_MACHINE_EXT_DRIVE_NAME "; do sleep 2; done

### 

echo -e "\n#### STAGE 5. Backup using Apple Time Machine app and block until it finishes:"
   # using tmutil that comes with macOS:
   # Check configured backup destinations:
tmutil destinationinfo
echo "Running Time Machine ..."
tmutil startbackup --block
   # Total copied: 6033.01 MB (6326071296 bytes)
   # Avg speed:    4503.65 MB/min (78706961 bytes/sec)
   # TODO: Save above Time Machine output statistics


echo -e "\n#### STAGE 6. Turn wifi back on:"
networksetup -setairportpower "$WIFI_IF" on


echo -e "\n#### STAGE 7. Eject $TIME_MACHINE_EXT_DRIVE_NAME:"
if [ -d "$TIME_MACHINE_EXT_DRIVE_NAME" ]; then  # currently mounted
   if ! diskutil eject "$TIME_MACHINE_EXT_DRIVE_NAME"; then
      echo "Failed to eject $TIME_MACHINE_EXT_DRIVE_NAME. Make sure no files or apps are currently using it."
      lsof +D "$TIME_MACHINE_EXT_DRIVE_NAME"
      exit 1
   else
      # RESPONSE: Disk /Volumes/64GB ejected
      echo "$TIME_MACHINE_EXT_DRIVE_NAME is safe to unplug."
   fi
fi


echo -e "\n#### STAGE 8. USB drive $USB_EXT_DRIVE_NAME is mounted for Ensure Files Backup:"
# Wait if external drive for backup is not plugged in:
diskutil info "/Volumes/$USB_EXT_DRIVE_NAME" >/dev/null 2>&1 || { echo "Error: Drive \"$USB_EXT_DRIVE_NAME\" not mounted! Run aborted." >&2; exit 1; }
until mount | grep -iq " on /Volumes/$USB_EXT_DRIVE_NAME "; do sleep 2; done

echo -e "\n#### STAGE 9. Backup browser bookmarks to USB drive \"$USB_EXT_DRIVE_NAME\":"

cp ~/Library/Application\ Support/Google/Chrome/Default/Bookmarks "/Volumes/$USB_EXT_DRIVE_NAME/Chrome-Bookmarks-$(date +%Y-%m-%d).json"

echo -e "\n#### STAGE 10. Backup Desktop, Documents, Downloads, Movies, Music, Pictures, Projects:"
rsync -avh --ignore-existing ~/Documents/ "/Volumes/$USB_EXT_DRIVE_NAME/Documents/"
   # -a (archive): Copies folders recursively while preserving permissions, symlinks, and timestamps.
   # -v (verbose) & -h (human-readable): Prints each copied file and readable sizes.
   # -n (dry run) To preview what would be copied without actually touching any files.

echo -e "\n#### STAGE 11. Backup Apple NoteStore.sqlite folder (+ attachments) in a tarball:"
tar -czf "/Volumes/$USB_EXT_DRIVE_NAME/Backups/AppleNotes-$(date +%Y-%m-%d).tar.gz" \
    -C "$HOME/Library/Group Containers" group.com.apple.notes
# TODO: Confirm the archive is readable and lists:
# tar -tzf "/Volumes/wdc6tb/Backups/AppleNotes-$(date +%Y-%m-%d).tar.gz" | head 

# echo -e "\n#### ? TODO: Backup GitHub: github-wilsonmar, bomonike :"

# echo -e "\n#### ? TODO: Backup apps survivorlibrary/, obsidian, gnucash"


#### 

echo -e "\n#### STAGE 12. Ensure WiFi ${WIFI_IF} is running"
networksetup -setairportpower "$WIFI_IF" on
sleep 5

#### 

echo -e "\n#### STAGE 13. Update apps installed from Apple Store:"
if command -v mas >/dev/null 2>&1; then
  mas upgrade
fi

####

echo -e "\n#### STAGE 14. Update packages/casks bottles (utilities) installed using Homebrew:"
if command -v brew >/dev/null 2>&1; then
  brew update
  # TECHNIQUE: Automatically reply yes when requested:
  yes | brew upgrade
  brew doctor
fi

# TECHNIQUE: Use AppleScript:
# osascript -e 'display notification "Wi-Fi enabled, and updates checked." with title "mac_updates"'

####

echo -e "\n#### STAGE 15. Update macOS system software (type user admin password before reboot):"
sudo softwareupdate -i -r
# OBSERVE: Due to reboot, lines after this will not be executed.
