#!/usr/bin/env bash
# Desktop Mode entry point. The existing helper owns all Steam reads and writes.
set -eu
title="Swamp Rabbit Surfers"
game=$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)

if command -v kdialog >/dev/null; then
    dialog=kdialog
elif command -v zenity >/dev/null; then
    dialog=zenity
else
    message="This installer needs KDialog or Zenity. See README.txt for manual setup in Steam."
    printf '%s\n' "$message" >&2
    notify-send "$title" "$message" 2>/dev/null || xdg-open "$game/README.txt"
    exit 1
fi

confirm() {
    if [[ $dialog == kdialog ]]; then
        kdialog --title "$title" --yes-label "$1" --no-label Cancel --yesno "$2"
    else
        zenity --title="$title" --question --no-markup --width=440 --ok-label="$1" --cancel-label=Cancel --text="$2"
    fi
}

fail() {
    if [[ $dialog == kdialog ]]; then
        kdialog --title "$title" --error "$1"
    else
        zenity --title="$title" --error --no-markup --width=440 --text="$1"
    fi
    exit 1
}

for file in launch.sh swamp_rabbit_surfers.x86_64 swamp_rabbit_surfers.pck libterrain.linux.release.x86_64.so \
            Steam/{add-to-steam.sh,add_to_steam.py,portrait.png,wide.png,hero.png,logo.png,icon.png,logo-position.json}; do
    [[ -f "$game/$file" && -s "$game/$file" && -r "$game/$file" ]] ||
        fail "Can't read $file. Extract the entire download into a new folder, then open the installer there."
done
for file in launch.sh swamp_rabbit_surfers.x86_64; do
    [[ -x "$game/$file" ]] ||
        fail "Right-click $file and open Properties → Permissions. Check “Is executable” and try again. If that doesn't work, extract the game in Home."
done
if [[ $game == *'"'* || $game == *$'\n'* ]]; then
    fail "Steam can't use this folder name. Move the game to a folder without double quotes or line breaks, then try again."
fi
command -v python3 >/dev/null || fail "Automatic setup needs Python 3. You can still add launch.sh using Games → Add a Non-Steam Game in Steam. See README.txt."
command -v pgrep >/dev/null || fail "Without pgrep we can't check that Steam has closed. Add launch.sh using Games → Add a Non-Steam Game in Steam, or install pgrep and try again."

confirm "Add to Steam" "Add the game and its artwork to each Steam profile on this device?

Steam will keep using the folder below.
$game

Keep this folder. To move it out of Downloads, choose Cancel, move the whole folder to Home → Games, then open the installer there." || exit 0

while ! result=$(/bin/bash "$game/Steam/add-to-steam.sh" 2>&1); do
    case $result in
        *"Could not check whether Steam"*|*"Cannot check Steam processes"*)
            fail "We couldn't verify that Steam has closed. Restart your device and try again, or follow the manual setup in README.txt." ;;
        *"Steam is running. Exit Steam"*)
            confirm "Try Again" "Steam is still running. Save any open games. In Steam, select Steam → Exit and wait for it to close. Closing just the window leaves Steam running.

Then select Try Again." || exit 0 ;;
        *"No Steam user profile"*)
            confirm "Try Again" "Open Steam and sign in once. Select Steam → Exit, wait for it to close, then try again." || exit 0 ;;
        *"Permission denied"*|*"Read-only file system"*)
            fail "Can't write to your Steam profile. Check that you are signed in as the owner of the Steam folder and it is writable, then try again." ;;
        *"No space left"*)
            fail "Free up space on the drive where Steam is installed, then run the installer again." ;;
        *)
            fail "Couldn't finish Steam setup. Sign in to Steam, exit it completely and try again. If it still fails, see README.txt for manual setup.

${result##*$'\n'}" ;;
    esac
done

message="Swamp Rabbit Surfers is in your Steam library with its artwork.

On Steam Deck, choose Return to Gaming Mode, then Library → Non-Steam → Swamp Rabbit Surfers. On a desktop, reopen Steam and select the game.

Stay online for the first download. Leave Proton off."
if [[ $dialog == kdialog ]]; then
    kdialog --title "$title" --msgbox "$message" || true
else
    zenity --title="$title" --info --no-markup --width=440 --text="$message" || true
fi
