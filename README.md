# Tidemark

A system monitor for the macOS menu bar, in the spirit of iStat Menus. It is an independent project with its own
code and artwork, and is not affiliated with Bjango.

| Item | Menu bar | Dropdown |
| --- | --- | --- |
| CPU | Usage | User and system history, each core, top processes, load average, uptime |
| GPU | Usage | History, renderer, tiler, memory in use |
| Memory | Pressure | Pressure and usage history, breakdown, swap, top processes |
| Disks | Read and write speed | History, space on each volume |
| Network | Upload and download speed | History, addresses, totals for each interface |
| Sensors | Hottest processor temperature | History, temperatures, fan speeds, system power |
| Battery | Charge | History, time remaining, maximum capacity, cycle count |
| Clock | Date and time | Calendar, world clocks |

Each item can show an icon, a graph, text, or any combination. Charts cover the last 3 minutes, hour, or 24 hours, and
show exact values on hover.

Tidemark makes no network requests, and does not need administrator rights.

## Building

Requires macOS 15 or later, Apple silicon, and Swift 6.2 or later. The Command Line Tools are enough; Xcode is not needed.

```sh
scripts/bundle.sh                # builds build/Tidemark.app
scripts/swiftpm.sh test          # runs the tests
```

### With Nix

```sh
nix run                          # builds and runs the app
nix build                        # builds result/Applications/Tidemark.app
```

To install it with nix-darwin, add the flake as an input and `inputs.tidemark.packages.aarch64-darwin.tidemark` to
`environment.systemPackages`.

The Nix build is signed ad hoc, so its signature changes with every build. The bundle is self-contained, so a copy of it
outside the store can be signed again with a lasting identity:

```sh
cp -R result/Applications/Tidemark.app . && chmod -R u+w Tidemark.app
codesign --force --deep --preserve-metadata=entitlements,flags --sign "My Identity" Tidemark.app
```

### Installing

Move `Tidemark.app` to `/Applications` before turning on "Open at login". The app is signed ad hoc unless
`CODESIGN_IDENTITY` is set.

To check the interface without opening it, render every view to PNG files using live data:

```sh
build/Tidemark.app/Contents/MacOS/Tidemark --render-previews previews
```

## Design

- `CSensors` is a C shim for the SMC and the private HID temperature interface.
- `TidemarkCore` holds the readers, history, and formatting. `SystemSampler` is an actor that owns the
  readers, and samples only the monitors that are visible. While a dropdown is closed,
  its details are refreshed every 30 seconds, because only the menu bar figures need to be current.
- `Tidemark` is the app. AppKit manages the menu bar items, and SwiftUI draws the dropdowns and settings.

Top processes come from `/usr/bin/top`, which runs only while the CPU or memory dropdown is open. An ordinary app cannot
read other users' processes itself.

Use `@ViewState` rather than `@State` in views: the macro behind `@State` ships only with Xcode.

## Limitations

- History is kept in memory, so it restarts with the app.
- There is no weather, fan control, or public IP address lookup.
- Temperatures use a private interface, which rules out the Mac App Store and could break in a macOS update.

## Licence

[MPL-2.0](LICENCE)
