<p align="center">
  <img src="docs/icon.png" width="128" alt="Intruder Alarm icon: a red beacon">
</p>

# Intruder Alarm

A menu bar trap for coworkers who touch your Mac while you are away.

Arm it and walk off. The Mac looks unlocked, but the desktop is only a frozen picture. The first person to move the mouse gets a siren at full volume, a flashing red screen and their own photo on it. Only your passphrase makes it stop.

## Features

- **Fake unlocked desktop.** A screenshot of your real desktop as bait, on every connected display. Prefer something subtler? Switch to a black screen that looks like a sleeping monitor.
- **Trips on any touch:** mouse movement, a click, a scroll or a wrong key.
- **Three photos** of the intruder, shown on screen and saved to `~/Pictures/Intruders`.
- **A siren that can't be muted.** The volume goes back to 100% twice a second, and returns to your own level once you disarm.
- **Blocked input.** Clicks and keys never reach your apps. ⌘Tab, ⌘Q, Force Quit, the Dock and the menu bar are off.
- **Silent disarm** for the owner, typos included.
- **Stays awake.** No display sleep, screen saver or automatic lock while armed.
- English and Polish interface.

## Requirements

- macOS 14 or later
- Apple silicon or Intel (universal binary; the Intel build is untested)

## Install

1. Download `IntruderAlarm.zip` from the [latest release](https://github.com/dmitrykostenkoweb/intruder-alarm/releases/latest) and unzip it.
2. Move `Intruder Alarm.app` to `Applications`.
3. The app is not notarized by Apple, so macOS blocks the first launch. Clear the quarantine flag once:

   ```bash
   xattr -dr com.apple.quarantine "/Applications/Intruder Alarm.app"
   ```

   Or try to open it, then go to **System Settings → Privacy & Security** and choose **Open Anyway**.

On first launch, choose a disarm passphrase. It is stored in your login keychain.

macOS asks for two permissions the first time you arm the alarm:

| Permission | Used for | Without it |
| --- | --- | --- |
| Camera | Photos of the intruder | The alarm works, without photos |
| Screen Recording | The fake desktop | You can arm with a black screen |

After allowing Screen Recording, quit and reopen the app.

## Use

1. Click the beacon in the menu bar and choose **Arm**. If the app is already running, opening it again from Spotlight does the same.
2. You have 5 seconds to let go of the mouse and leave. **Cancel Arming** in the menu calls it off.
3. When you are back, don't touch the mouse. Hold <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> and type your passphrase. There is no text field, just type.

Keys pressed with <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> held never set off the alarm, so after a typo you simply start again. Typing the passphrase without them works too, but then the first wrong letter trips it. Prefer letters over digits, because some digits with these modifiers are system shortcuts.

**Try it first:** **Test Silently (30 s)** runs everything except the siren and disarms itself.

### Forgot the passphrase?

Run `pkill "Intruder Alarm"` over SSH, or hold the power button. Then choose **Change Passphrase…** in the menu.

## How it works

| File | Role |
| --- | --- |
| `Sources/AppDelegate.swift` | Menu bar item, settings, permissions |
| `Sources/AlarmSession.swift` | One run: countdown, screen cover, alarm, disarm |
| `Sources/Detector.swift` | Decides whether input is ignored, trips the alarm or disarms it |
| `Sources/Camera.swift` | Photo burst |
| `Sources/Siren.swift` | Synthesised siren and volume override |
| `Sources/Passphrase.swift` | Keychain storage and the passphrase dialog |

The app covers each display with a borderless window above everything else and swallows all input. macOS kiosk options disable app switching and Force Quit. The fake desktop comes from ScreenCaptureKit.

## Build from source

You need the Xcode Command Line Tools (`xcode-select --install`). There is no Xcode project and there are no dependencies.

```bash
git clone https://github.com/dmitrykostenkoweb/intruder-alarm.git
cd intruder-alarm
./build.sh install
```

`./build.sh` builds `build/Intruder Alarm.app`, `./build.sh install` also copies it to `~/Applications`, `./build.sh test` runs the detector tests and `./build.sh release` zips the app.

## Limitations

- **This is a prank, not a security tool.** The power button, closing the lid and SSH all get around it. To protect your data, lock the screen with <kbd>⌃</kbd> <kbd>⌘</kbd> <kbd>Q</kbd>.
- The clock on the fake desktop stands still.
- The camera light turns on while photos are taken.
- The siren plays through the current output, so unplug your headphones.
- The app is signed ad hoc, so macOS may ask for the permissions and keychain access again after every rebuild.

## Privacy

Photos stay on your Mac and nothing is sent anywhere. Taking pictures of people may be restricted by law or by company policy where you are, so keep it among people who will laugh about it, and delete the photos if they ask.

## License

[MIT](LICENSE)
