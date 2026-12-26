<img src="docs/icon.png" width="96" alt="">

# Glide

Smooth scrolling for any mouse wheel on macOS. Each notch becomes a short, fluid movement instead of a jump. Trackpads and Magic Mouse are left alone.

No account, no tracking. The only network request Glide makes is a daily check for a new version on GitHub, which you can turn off in Settings.

[**Download for Mac**](https://github.com/Drayk0/glide/releases/latest/download/Glide.dmg) · [Français](README.fr.md)

![Glide's scrolling settings: distance, duration, curve, acceleration and a test area](docs/screenshot.png)

## Install

macOS 14 or later, Apple Silicon or Intel.

1. [Download Glide.dmg](https://github.com/Drayk0/glide/releases/latest/download/Glide.dmg), open it and drag **Glide** onto the Applications folder.
2. Open it. macOS blocks it the first time, because the app is not notarized by Apple. Click **Done**.
3. Go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway**.

Or do it all with one command in Terminal, without that warning:

```sh
curl -fsSL https://raw.githubusercontent.com/Drayk0/glide/main/install.sh | bash
```

Then allow Glide in **System Settings › Privacy & Security › Accessibility**. It needs this to change what the wheel does. If you had version 1.0, remove Glide from that list and add it back once. Later updates keep the permission.

Glide adds itself to your login items the first time it runs. You can turn that off in its settings.

## Features

- Five curves, with distance, duration and acceleration to taste, and an area to try them
- Rules per app: off, general settings, or settings of its own
- Turns itself off in games
- **⌃⌥S** turns Glide on or off from anywhere (can be changed)
- ⇧ + wheel scrolls sideways; zooming with ⌘, ⌥ or ⌃ + wheel is untouched
- Can reverse the wheel without touching the trackpad
- Speaks English and French, following your Mac

Glide lives in the menu bar, under the mouse icon. If you don't see it, your menu bar may be full.

With a high-resolution wheel, each small step counts as a notch: lower the distance if scrolling feels too fast.

## Updates

Once a day, Glide asks GitHub whether there is a new version. You choose what happens next in **Settings**:

- **Notify me** (the default): a notification that opens the release page. Nothing is installed without you.
- **Automatic**: the update is installed while the settings window is closed. Your settings are kept.
- **Don't check**: Glide never uses the network.

An update is installed only if it carries the developer's signature.

## Build from source

Requires macOS 14 and Xcode 15.3 or later (or its command line tools, Swift 5.10).

```sh
./build.sh            # builds build/Glide.app
./build.sh --install  # copies it to /Applications and launches it
./build.sh --release  # universal app, as build/Glide.dmg and build/Glide.zip
```

The app is signed with your Apple Development certificate if you have one, otherwise ad hoc. With an ad hoc signature macOS sees every rebuild as a new app: after rebuilding, remove Glide from the Accessibility list and add it again.

Self-test: `swift build && .build/debug/Glide --selftest`

## Uninstall

In **Settings**, click **Uninstall Glide…** It removes the app, its settings, its login item and its Accessibility permission.

## License

[MIT](LICENSE) © 2026 Drayk0
