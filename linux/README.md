# Fabaka for Linux

The Linux version runs on Omarchy with Lua-based Hyprland and Quickshell. It uses window metadata and app icons without capturing the screen. Only windows appear, including minimized windows and windows on other workspaces.

## Restore or update

From a checkout, run `./linux/install` as your desktop user. From the Linux release archive, extract it and run `./install` in the extracted directory. You need Omarchy's existing `hypr/bindings.lua` and `hypr/autostart.lua`, plus `qs` and `hyprctl`.

The installer prints a backup directory, copies the files below, and adds one line each to the bindings and autostart files. It reloads Hyprland and starts Fabaka in a running session. Otherwise Fabaka starts at login. You can delete the checkout after installation.

| File under `~/.config` or `$XDG_CONFIG_HOME` | Purpose |
| --- | --- |
| `quickshell/fabaka/shell.qml` | Window list, selection and actions |
| `hypr/fabaka.lua` | Alt release, remote session exceptions and switching without cursor movement |
| `hypr/bindings.lua` | Loads the module with `require("hypr.fabaka")` |
| `hypr/autostart.lua` | Starts the panel with `o.launch_on_start("qs -n -c fabaka")` |

## Use

Tap Alt+Tab to return to the previous window. Hold Alt and press Tab or the arrow keys to move through the list. Shift+Tab goes backward. Release Alt, press Enter or click to select. Escape cancels. Super+Tab keeps cycling workspaces.

W requests a window close. Q uses the app's tray Quit action when available, otherwise it requests that the windows belonging to the same process close. Background processes may remain. During a switch, Hyprland briefly disables animations and then restores the previous setting.

## Check or remove

Run `./linux/test` from the repo to check installation and upgrades in a temporary config directory. For a desktop check, open windows on different workspaces. Tap Alt+Tab twice and confirm you return to the starting window without moving the pointer. Hold Alt+Tab, verify the list, then press Escape. Check `hyprctl configerrors` and `qs -c fabaka log` if needed.

To remove Fabaka, delete the two lines shown above from bindings and autostart, run `hyprctl reload` and `qs -c fabaka kill`, then remove the two copied files.
