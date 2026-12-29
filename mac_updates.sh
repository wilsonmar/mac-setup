#!/usr/bin/env bash

lastchange="26-12-28 v024 npm latest @mac_updates.sh"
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

# POLICY: Add measurement of run time captured at the beginning and shown at the end of the run. 
START_EPOCH=$(date +%s)
WIFI_TURNED_OFF=0
report_run_time() {
  local status="$1" end_epoch elapsed
  end_epoch=$(date +%s)
  elapsed=$((end_epoch - START_EPOCH))
  printf '\n#### RUN TIME: %02d:%02d:%02d (%d seconds), exit status %d\n' \
    $((elapsed / 3600)) $((elapsed % 3600 / 60)) $((elapsed % 60)) "$elapsed" "$status"
}
on_exit() {
  local status=$?
  trap - EXIT
  if [ "$WIFI_TURNED_OFF" = 1 ]; then
    echo -e "\n#### Run ended before Wi-Fi was restored. Turning Wi-Fi $WIFI_IF back on."
    networksetup -setairportpower "$WIFI_IF" on
    WIFI_TURNED_OFF=0
  fi
  report_run_time "$status"
}
# POLICY: Show the run time even when the run is exited prematurely.
trap on_exit EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Fallbacks, used only when ~/mac-setup.env is missing or does not set a variable:
FALLBACK_WIFI_IF="en0"
FALLBACK_TIME_MACHINE_EXT_DRIVE_NAME="Extreme SSD"
FALLBACK_USB_EXT_DRIVE_NAME="wdc6tb"

# Seconds to wait for an external drive to mount before giving up:
MOUNT_TIMEOUT_SECS=600

# Waits for /Volumes/$1 to mount, checking every 2 seconds. Returns 1 after MOUNT_TIMEOUT_SECS.
wait_for_mount() {
  local volume="$1" waited=0 listing previous=""
  echo "Waiting up to ${MOUNT_TIMEOUT_SECS} seconds for $volume to mount (Ctrl-C to stop):"
  until mount | grep -iq " on /Volumes/$volume "; do
    if (( waited >= MOUNT_TIMEOUT_SECS )); then
      echo "Timed out: $volume not mounted after ${MOUNT_TIMEOUT_SECS} seconds." >&2
      echo "Contents of /Volumes right now (match the name exactly):" >&2
      ls -1 /Volumes | sed 's/^/  /' >&2
      return 1
    fi
    listing=$(ls -1 /Volumes | sed 's/^/  /')
    if [ "$listing" != "$previous" ]; then
      echo "/Volumes now contains:"
      echo "$listing"
      previous="$listing"
    fi
    if (( waited > 0 && waited % 60 == 0 )); then
      echo "Still waiting for $volume: ${waited} of ${MOUNT_TIMEOUT_SECS} seconds."
    fi
    sleep 2
    waited=$((waited + 2))
  done
  echo "$volume is mounted."
}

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
WIFI_TURNED_OFF=1
networksetup -setairportpower "$WIFI_IF" off
sleep 5

# echo -e "\n####  ? TODO: Use flock to stop apps running during backup:"

echo -e "\n#### STAGE 4. Ensure USB drive $TIME_MACHINE_EXT_DRIVE_NAME is mounted for Time Machine Backup:"
# Wait if external drive for backup is not plugged in (skips STAGE 5 after MOUNT_TIMEOUT_SECS):
# POLICY: Use until mount which loops to avoid hard exit after "not mounted! Run aborted." error.
if wait_for_mount "$TIME_MACHINE_EXT_DRIVE_NAME"; then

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
else
  echo "Skipped STAGE 5: $TIME_MACHINE_EXT_DRIVE_NAME was not mounted."
fi


echo -e "\n#### STAGE 6. Turn wifi back on:"
networksetup -setairportpower "$WIFI_IF" on
WIFI_TURNED_OFF=0


echo -e "\n#### STAGE 7. Eject $TIME_MACHINE_EXT_DRIVE_NAME:"
if mount | grep -iq " on /Volumes/$TIME_MACHINE_EXT_DRIVE_NAME "; then  # currently mounted
   if ! diskutil eject "$TIME_MACHINE_EXT_DRIVE_NAME"; then
      echo "Failed to eject $TIME_MACHINE_EXT_DRIVE_NAME. Make sure no files or apps are currently using it."
      lsof +D "/Volumes/$TIME_MACHINE_EXT_DRIVE_NAME"
      echo "Continuing without ejecting $TIME_MACHINE_EXT_DRIVE_NAME."
   else
      # RESPONSE: Disk /Volumes/64GB ejected
      echo "$TIME_MACHINE_EXT_DRIVE_NAME is safe to unplug."
   fi
else
  echo "$TIME_MACHINE_EXT_DRIVE_NAME is not mounted; nothing to eject."
fi


echo -e "\n#### STAGE 8. USB drive $USB_EXT_DRIVE_NAME is mounted for Ensure Files Backup:"
# Wait if external drive for backup is not plugged in (skips STAGES 9-11 after MOUNT_TIMEOUT_SECS):
# POLICY: Use until mount which loops to avoid hard exit after "not mounted! Run aborted." error.
if wait_for_mount "$USB_EXT_DRIVE_NAME"; then


echo -e "\n#### STAGE 9. Backup browser bookmarks to USB drive \"$USB_EXT_DRIVE_NAME\":"

if [ -d "/Applications/Safari.app" ] || [ -d "$HOME/Applications/Safari.app" ]; then
   echo "Safari browser is installed. Bookmarks plist being saved"
   cp ~/Library/Safari/Bookmarks.plist \
      "/Volumes/$USB_EXT_DRIVE_NAME/Safari-Bookmarks-$(date +%Y-%m-%d).plist"
   # To restore a .plist backup later: Quit Safari and copy the saved file back over ~/Library/Safari/Bookmarks.plist
else
   echo "Safari is NOT installed"
fi

if [[ -d "/Applications/Brave Browser.app" || -d "$HOME/Applications/Brave Browser.app" ]]; then
   echo "Brave Browser is installed. Bookmarks being saved"
   cp -p "$HOME/Library/Application Support/BraveSoftware/Brave-Browser/Default/Bookmarks" \
         "/Volumes/$USB_EXT_DRIVE_NAME/brave-bookmarks-$(date +%Y-%m-%d).json"
else
   echo "Brave Browser is NOT installed."
fi

if [ -d "/Applications/Google Chrome.app" ] || [ -d "$HOME/Applications/Google Chrome.app" ]; then
   echo "Google Chrome is installed. Bookmarks being saved"
   cp ~/Library/Application\ Support/Google/Chrome/Default/Bookmarks \
      "/Volumes/$USB_EXT_DRIVE_NAME/Chrome-Bookmarks-$(date +%Y-%m-%d).json"
else
   echo "Google Chrome is NOT installed"
fi

if [ -d "/Applications/Firefox.app" ] || [ -d "$HOME/Applications/Firefox.app" ]; then
   echo "Firefox is installed. Bookmarks being saved"
   PROFILE_DIR="$(find "$HOME/Library/Application Support/Firefox/Profiles" -maxdepth 1 -type d -name '*.default-release' | head -n 1)"
   DEST="/Volumes/$USB_EXT_DRIVE_NAME/firefox-backups/places-$(date +%Y-%m-%d).sqlite"
   mkdir -p "$(dirname "$DEST")"
   sqlite3 "$PROFILE_DIR/places.sqlite" ".backup '$DEST'"
else
  echo "Firefox is NOT installed"
fi


echo -e "\n#### STAGE 10. Backup Desktop, Documents, Downloads, Movies, Music, Pictures, Projects:"
rsync -avh --ignore-existing ~/Documents/ "/Volumes/$USB_EXT_DRIVE_NAME/Documents/"
   # -a (archive): Copies folders recursively while preserving permissions, symlinks, and timestamps.
   # -v (verbose) & -h (human-readable): Prints each copied file and readable sizes.
   # -n (dry run) To preview what would be copied without actually touching any files.


echo -e "\n#### STAGE 11. Backup Apple NoteStore.sqlite folder (+ attachments) in a tarball:"
tar -czf "/Volumes/$USB_EXT_DRIVE_NAME/Backups/AppleNotes-$(date +%Y-%m-%d).tar.gz" \
    -C "$HOME/Library/Group Containers" group.com.apple.notes
else
  echo "Skipped STAGES 9-11: $USB_EXT_DRIVE_NAME was not mounted."
fi
# TODO: Confirm the archive is readable and lists:
# tar -tzf "/Volumes/$USB_EXT_DRIVE_NAME/Backups/AppleNotes-$(date +%Y-%m-%d).tar.gz" | head 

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

####

echo -e "\n#### STAGE 16. Update NPM packages:"
if command -v npm >/dev/null 2>&1; then
  npm outdated -g --depth=0
     # Package                 Current  Wanted  Latest  Location                             Depended by
     # @coinbase/coinbase-cli    0.0.4  0.0.15  0.0.15  node_modules/@coinbase/coinbase-cli  global
  npm install -g npm@latest --long
     # change npm 12.2.3 => 12.2.3
fi

# TECHNIQUE: Use AppleScript:
# osascript -e 'display notification "Wi-Fi enabled, and updates checked." with title "mac_updates"'

####

echo -e "\n#### STAGE 16. Update macOS system software (type user admin password before reboot):"
sudo softwareupdate -i -r
# OBSERVE: Due to reboot, lines after this will not be executed.
