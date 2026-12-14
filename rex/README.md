# Rex on macOS

Link this directory with `ln -s "$HOME/code/configs/rex" "$HOME/.config/rex"` if the destination does not exist. Rex loads `init.lua` for bindings and actions. It starts empty so Rex keeps its defaults.

Appearance is separate. Install JetBrains Mono with `brew install --cask font-jetbrains-mono`. Keep Ghostty installed for the first GitHub Dark import. Enable Remote Control in Rex's General settings and Advanced appearance under Developer → Experimental Features.

Run `rex client list` and use the Mac app's ID in `~/.config/rex/appearance.sh CLIENT_ID`. The script selects the font and theme through Rex and writes window preferences using Rex 1.0's internal macOS keys. Restart Rex and check Interface → Advanced customization after applying. These keys may change between versions.
