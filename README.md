# ChildAudioPlayer (Objective-C, iPad)

An iPad audio player app in Objective‑C designed for kids, with simple big controls, folder/file picking, skip ±5s, variable speed, repeat/shuffle, background playback with lock‑screen controls, a parent‑controlled sleep timer with passcode, and playlist persistence.

## Features
- File/Folder picker (mp3, m4a, aac, wav, caf)
- Playlist list with delete and reordering
- Playback: Play/Pause, ±5 seconds, speeds 0.5x / 0.75x / 1.0x / 1.25x
- Repeat (off/all/one) and Shuffle
- Background audio + lock‑screen/Control Center controls
- Sleep timer with parent passcode (securely stored in Keychain)
- Auto‑resume after unlock (optional)
- Remembers playlist and last playback position

## Requirements
- Xcode 13+ (tested with latest Xcode)
- iOS 13.0+ target (folder picker requires iOS 14+)

## Build (CLI)
- Build for Simulator:
  - `make build`
- Clean derived data and build artifacts:
  - `make clean`

The Makefile uses `xcodebuild` with:
- Project: `ChildAudioPlayer.xcodeproj`
- Scheme: `ChildAudioPlayer`
- Configuration: `Debug` (override with `CONFIG=Release`)
- SDK: `iphonesimulator` (override with `SDK=iphoneos` for device builds)

Examples:
- `make build CONFIG=Release`
- `make build SDK=iphoneos`

## Open in Xcode
- Double‑click `ChildAudioPlayer.xcodeproj` and run on an iPad simulator or device.

## Notes
- Background playback is enabled via `UIBackgroundModes = audio`.
- To allow kids to use lock‑screen controls while locked, parent must unlock the app after the sleep timer ends.
- Passcode is stored in Keychain (per device). You can change or clear it in code via the Keychain helpers in `ViewController.m`.

## Repository Hygiene
This repo includes a `.gitignore` tuned for Xcode/iOS projects to avoid committing user data and build products.

