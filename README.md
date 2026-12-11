# mac-style-window-switcher

A macOS-style window switcher for Windows, written in [AutoHotkey v2](https://www.autohotkey.com/).

Windows' Alt+Tab lists every window separately. This script replaces it with an app switcher that groups windows by application, like Cmd+Tab on a Mac. It also adds a shortcut to cycle through the windows of the current app, like Cmd+\` on a Mac.

<!-- Add a screenshot or GIF here, e.g. ![Switcher](docs/screenshot.png) -->

## Features

- **One entry per app in Alt+Tab.** Windows are grouped by executable, and each app is shown by its icon and name.
- **Window count badge.** Apps with two or more windows get a small badge showing how many windows they have.
- **Window row with live previews.** When the selected app has several windows, a second row appears with a live preview and the title of each one. The first window is focused automatically.
- **Alt+º (the key above Tab) for windows of the current app.** It works like Cmd+\` on a Mac and shows a list of the app's windows.
- **Instant switch on a quick tap.** If you release Alt quickly, the switch happens without the UI ever appearing.
- **Brings the whole app forward.** Choosing an app brings all of its windows to the front, not just one. You can turn this off in the settings.
- **Crisp icons.** Icons are rendered at the exact pixel size, so they stay sharp on high-DPI displays.
- **Minimized windows included.** They are counted in the badge and listed in the switcher.
- **Mouse support.** You can click an app or a window to pick it.

## Requirements

- Windows 10 or 11. On Windows 11 the switcher also gets rounded corners.
- [AutoHotkey v2.0](https://www.autohotkey.com/) or later.

## Installation

1. Install AutoHotkey v2. You can download it from [autohotkey.com](https://www.autohotkey.com/) or run:
   ```powershell
   winget install AutoHotkey.AutoHotkey
   ```
2. Download `MacStyleSwitcher.ahk` and double-click it. A green "H" icon appears in the system tray.
3. *(Optional)* To run it at startup, press `Win+R`, type `shell:startup`, and put the script (or a shortcut to it) in that folder.
4. *(Optional)* To get a standalone `.exe` that runs without AutoHotkey installed, right-click the script and choose **Compile Script**.

## Usage

| Shortcut | Action |
|---|---|
| `Alt+Tab` / `Alt+Shift+Tab` | Switch between apps |
| `Alt+º` / `Alt+Shift+º` | Switch between windows of the active app |

While the Alt+Tab switcher is open, keep holding Alt and use these keys:

| Key | Action |
|---|---|
| `Tab` / `Shift+Tab` | Next / previous app |
| `º` / `Shift+º` | Next / previous window of the selected app |
| `←` / `→` | Move within the focused row |
| `↓` / `↑` | Move to the windows row / back to the apps row |
| Click | Pick that app or window |
| `Esc` | Cancel |
| Release `Alt` or `Enter` | Confirm |

What happens when you confirm depends on which row has the focus:

- **Windows row focused:** only that window is activated.
- **Apps row focused:** every window of the app is brought to the front, with the most recently used one on top.

> **Note on the º key:** the script binds the physical key above Tab (scan code `SC029`), not the character it produces. That key is `º` on a Spanish layout and `` ` `` on a US layout, so the shortcut works the same whatever your keyboard layout is.

## Configuration

The settings are at the top of the script:

```autohotkey
ICON_SIZE  := 64        ; icon size in Alt+Tab
DELAY_MS   := 120       ; wait before showing the switcher (quick tap = instant switch)
BRING_ALL  := true      ; Alt+Tab brings every window of the app to the front, like on Mac
COLOR_BG   := "1E1E1E"  ; background
COLOR_SEL  := "0A84FF"  ; selection highlight
COLOR_TEXT := "FFFFFF"  ; text
```

After you edit them, double-click the script again to reload it.

## Known limitations

- **Elevated windows:** when the active window runs as administrator, the script cannot intercept the keyboard and Windows' native Alt+Tab appears instead. To avoid this, right-click the script and choose **Run with UI access**. That option is only available when AutoHotkey is installed in Program Files.
- **Microsoft Store apps:** apps such as Calculator or Settings all run under the same host process (`ApplicationFrameHost.exe`). Because of that, they are grouped together and shown with a generic icon.
- **Minimized windows:** they have no live preview, because Windows does not render them. They are shown with a "Minimized" placeholder instead.
- **Virtual desktops:** only windows on the current virtual desktop are listed.

## License

[MIT](LICENSE)
