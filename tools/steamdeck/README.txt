Swamp Rabbit Surfers {version} · Linux and Steam Deck

Add the game and artwork to Steam without a terminal

1. On Steam Deck choose Steam → Power → Switch to Desktop. Sign in to Steam once.
2. In Dolphin, right-click the downloaded archive (left trigger) and choose
   Extract → Extract Here. Move the whole game folder (usually named
   SwampRabbitSurfers) to a permanent spot, such as Games in your Home
   folder. If you see loose files, keep them together in a new game folder.
3. Open that folder and double-click the icon for
   Install Swamp Rabbit Surfers.desktop
   The .desktop ending may be hidden. If you see a rename box, press Escape
   and double-click the picture above the name. For a download you trust,
   choose Execute or Continue if asked. If it opens as text, right-click it,
   open Properties → Permissions and check “Is executable”.
4. Choose Add to Steam. If Steam is running, save any open games, choose
   Steam → Exit and then Try Again. Setup adds the native shortcut and library
   art for each local Steam profile. Keep this folder here after setup.
5. Choose Return to Gaming Mode → Library → Non-Steam → Swamp Rabbit Surfers.
   On desktop Linux, reopen Steam and select the game in your library.
   Stay online for the first game download. Leave Proton off.

Setup needs Python 3, pgrep and either KDialog or Zenity. If you move the
folder, run the installer again from its new location to update the shortcut.
For manual setup, open Steam → Games → Add a Non-Steam Game → Browse, choose
All Files and select launch.sh. See Steam/README.txt for artwork and backups.

To play outside Steam, run ./launch.sh. For troubleshooting use ./launch.sh --deck-basic.
Six independent Story / Free Play slots. Legacy saves are preserved.
Start pauses, X interacts, LB opens the mission map and D-pad right or L3 opens Actions.
