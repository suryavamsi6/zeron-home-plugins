# Android Mirror

![Android app drawer in Zeron’s side panel with navigation and text controls](../screenshots/android-mirror.png)

A live Android emulator (or phone) display in Zeron's side panel, with input
injection — and agent tools so your coding agents can live-test Android apps
while you watch.

## What it does

- **Live mirror**: frames are captured over `adb` (`screencap` + `pull`) and
  drawn in a panel tab, as fast as adb allows (about 1–2 frames a second).
- **Input**: tap, swipe, long-press and scroll right on the mirrored screen;
  Back / Home / Recents / Enter / volume keys; typing text into the device.
- **Agent tools**: agents in your chats can list devices, capture screenshots,
  tap, swipe, send keys, type text, install APKs and launch apps — the whole
  build → install → launch → look → tap loop, on their own.

## Setup

Windows only. Use recent Android SDK Platform-Tools (tested with 36.0.2)
and the standard %LOCALAPPDATA%\Temp and %LOCALAPPDATA%\Zeron locations.
The panel derives these from the local adb server-status log path.

**Use a locally authored copy for the live panel.** Zeron signs image files
inside the plugin directory. On another author's installation, writing new
frames may invalidate the signature. Do not distribute a running copy.
The plugin never boots or stops an emulator. An agent should start an AVD
only for a requested test, wait for sys.boot_completed=1, then stop only
the emulator it started. The open panel checks for a ready device every
five seconds while disconnected.

1. **adb must be on the PATH** as `adb` (the plugin runs it by name). It is
   part of the Android SDK's `platform-tools`. If `where adb` finds nothing,
   add the platform-tools folder to your PATH (or copy `adb.exe` with its
   `AdbWinApi.dll`/`AdbWinUsbApi.dll` into a folder already on the PATH).
2. Start an emulator (Android Studio, or `emulator -avd <name>`) or plug in a
   phone with USB debugging on. `adb devices` should list it as `device`.
3. Allow the plugin in Zeron (Settings → Plugins → Android Mirror). It runs
   `adb` as you, which the consent sheet says plainly.
4. In any chat, open the side panel and choose **Android mirror** (key `A`).

## Using the mirror

- **Next device** cycles through ready devices. Refresh after attaching another.
- **Tap**: click. **Swipe/drag**: press and drag. **Long-press**: hold still.
- **Scroll** with the mouse wheel over the screen.
- The keys row sends Back, Home, Recents, Enter, volume up/down.
- The field at the bottom types text into whatever is focused on the device
  (press Type or Enter). Use printable ASCII without literal `%s`.
- **Pause** stops capturing and panel input; **Resume** starts it again.

## Agent tools

Available to any chat while Zeron is open on this device:

| tool | what it does |
|---|---|
| `android_devices` | list devices adb sees |
| `android_capture` | screenshot to a PNG file; returns its path (default `.android-mirror.png` in the chat's folder) and the screen size |
| `android_tap` | tap at device pixel coordinates |
| `android_swipe` | swipe/drag between coordinates (same start/end = long press) |
| `android_key` | key events: back, home, recents, power, volup, voldown, enter, del, or a number |
| `android_text` | type into the focused field |
| `android_install` | install/replace an APK from a path on this computer |
| `android_launch` | launch an app by package name (optionally a specific activity) |

A typical live-test loop for an agent: build the APK → `android_install` →
`android_launch` → `android_capture` → read the PNG → `android_tap` …
→ `android_capture` again to verify.

Coordinates are in the device screen's pixels, origin top-left — read them
from a capture (`android_capture` returns the size).

## Settings

- **Frame interval** (500 ms default): how often a new frame is grabbed.
  Frames take as long as they take (300–900 ms over adb), so lower values
  mostly reduce the idle gap between captures.

Frames land in the plugin's own folder as a handful of rotating
`zmirror-f*.png` files. They have to: Zeron only draws plugin images from
the plugin's folder, and never from dotfiles or dot-folders — so the frames
are visible, non-hidden files, and Zeron re-signs the plugin as they rotate.
These files contain screen contents. Stop capture, remove them and re-sign
before exporting. The device also retains the last panel and agent images
in `/sdcard/.zmirror.png` and `/sdcard/.zmirror-agent.png`.

## Limits

- This is periodic frame capture, not video: expect a frame every half second
  to second, not 30 fps. For a fluid realtime window, scrcpy is the right
  tool; this plugin is for glanceable live testing inside Zeron.
- Text input uses adb's `input text`, which cannot type every character
  (notably no Unicode or literal `%s`). For heavy typing, use the
  device keyboard with taps.
- One mirror is shared across all chats and tabs: the device it shows is the
  one picked in the toolbar (the first ready device, by default).
- The mirrored image needs the window to draw; if Zeron's window is hidden,
  frames may pause until it is back.
