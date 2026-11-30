# Google Messages for Mac

A lightweight, native macOS wrapper for [Google Messages for Web](https://messages.google.com/web) built with Swift, AppKit, and `WKWebView`.

> **Note:** This is an unofficial open-source wrapper and is not affiliated with Google.

## Features
- **Native macOS Notifications**: Bridges Web Notifications to `UNUserNotificationCenter` (banners, sounds, and click-to-focus).
- **Dock Unread Badge**: Automatically updates the Dock icon badge from unread message counts.
- **Background Keep-Alive**: Closing the window (`Cmd+W` or red `×` button) hides it instead of quitting, so you keep receiving notifications. Use `Cmd+Q` to quit.
- **OAuth & External Links**: Google Sign-In popups open in an integrated window; external links open in your default browser.
- **File Attachments & Media**: Supports attaching photos/files via the native macOS file picker and microphone/camera permissions.
- **Standard Mac Shortcuts**: `Cmd+C/V/X/A/Z`, `Cmd+R` to reload, `Cmd+ +/-/0` to zoom, and remembered window size/position.

## Requirements
- macOS 13.0 (Ventura) or later
- Xcode Command Line Tools (`xcode-select --install`) — full Xcode is **not** required

## Build & Install

```bash
git clone https://github.com/one2escape/google-messages-mac.git
cd google-messages-mac
./build.sh --install
```

This compiles the app, generates `AppIcon.icns`, ad-hoc signs the bundle, and installs **Google Messages.app** into `~/Applications`.

To build locally into `build/Google Messages.app` without installing:

```bash
./build.sh
```

## First Launch
1. Open **Google Messages.app** from `~/Applications` (or Spotlight).
2. Allow notifications when macOS prompts you.
3. Pair with your Android phone via QR code or sign in with your Google Account.
4. *(Optional)* Right-click the Dock icon → **Options → Open at Login** so it stays running automatically.

## License
[MIT](LICENSE)
