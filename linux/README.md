# Fabaka for Linux

The Linux version runs on Omarchy with Lua-based Hyprland and Quickshell. It uses window metadata and app icons without capturing the screen. Only windows appear, including minimized windows and windows on other workspaces.

## Restore or update

From a checkout, run `./linux/install` as your desktop user. From the Linux release archive, extract it and run `./install` in the extracted directory. You need Omarchy's existing `hypr/bindings.lua` and `hypr/autostart.lua`, plus `qs`, `hyprctl` and a systemd user session.

The installer prints a backup directory, copies the files below, and loads the bindings and enables a systemd user service. Upgrades remove the old direct launch from `autostart.lua`. It reloads Hyprland and starts Fabaka in a running session. Otherwise Fabaka starts at login. You can delete the checkout after installation.

| File under `~/.config` or `$XDG_CONFIG_HOME` | Purpose |
| --- | --- |
| `quickshell/fabaka/shell.qml` | Window list, selection and actions |
| `hypr/fabaka.lua` | Alt release, remote session exceptions and switching without cursor movement |
| `hypr/bindings.lua` | Loads the module with `require("hypr.fabaka")` |
| `systemd/user/fabaka.service` | Starts with the graphical session and restarts the panel if it exits |

## Use

Tap Alt+Tab to return to the previous window. Hold Alt and press Tab or the arrow keys to move through the list. Shift+Tab goes backward. Release Alt, press Enter or click to select. Escape cancels. Super+Tab keeps cycling workspaces.

W requests a window close. Q quits the selected app: it triggers the app's tray Quit action when available and terminates the process with `SIGTERM` (just like ⌘Q on macOS), so tray and background apps actually exit. Both Alt+Q/W and Super+Q/W are captured by Fabaka while the switcher is open. During a switch, Hyprland briefly disables animations and then restores the previous setting.

## Check or remove

Run `./linux/test-quit` to verify that Q terminates an app that ignores window close (simulating close-to-tray behavior) while W only requests a window close, and that the `fabaka` submap captures Q/W bindings cleanly.

Run `./linux/test-fullscreen` on a workspace without a fullscreen app to test the installed switcher. It uses `foot` and `jq`, opens two temporary terminals, and checks that switching works in both directions when one covers the other.

Run `./linux/test` from the repo to check installation and upgrades in a temporary config directory. For a desktop check, open windows on different workspaces. Tap Alt+Tab twice and confirm you return to the starting window without moving the pointer. Hold Alt+Tab, verify the list, then press Escape. Check `hyprctl configerrors` and `journalctl --user -u fabaka.service` if needed.

To restart the panel, run `systemctl --user restart fabaka.service`.

To remove Fabaka, run `systemctl --user disable --now fabaka.service`, delete the `require("hypr.fabaka")` line from `bindings.lua` and run `hyprctl reload`. Remove the copied Lua module, QML file and service file, then run `systemctl --user daemon-reload`.
