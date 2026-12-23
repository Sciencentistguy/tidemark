<div align="center">
  <img src="docs/images/icon.png" alt="" width="128" height="128">
  <h1>Tidemark</h1>
  <p>A system monitor for the macOS menu bar.</p>
  <p>
    <a href="#installation">Installation</a>
    &nbsp;·&nbsp; <a href="#development">Development</a>
    &nbsp;·&nbsp; macOS 15 or later, Apple silicon
  </p>
  <img src="docs/images/menu-bar.png" alt="Tidemark's menu bar items: CPU, GPU, memory, disks, network, sensors, battery, and clock" width="810">
</div>

<br>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/dropdowns-dark.png">
    <img src="docs/images/dropdowns-light.png" alt="Three dropdowns: GPU, with a usage chart; Sensors, with temperatures, fan speeds, and system power; and Clock, with a calendar and world clocks" width="810">
  </picture>
</p>

## Features

- **Show only what you want.** Turn each item on or off, and give it an icon, a graph, text, or any combination.
- **Look back.** Charts cover the last 3 minutes, hour, or 24 hours, and show exact values on hover.
- **Light on resources.** Only the monitors you can see are sampled, and closed dropdowns refresh their details less often.
- **Completely Private.** Tidemark makes no network requests, and runs as a regular user.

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

## Installation

Tidemark can be built with the bundled script, or with Nix.

### From source

You need Swift 6.2 or later, and [Rust](https://rustup.rs) 1.85 or later. The Command Line Tools are enough; Xcode is
not needed. If Cargo is missing but Nix is installed, the script gets Cargo from Nixpkgs.

Note: Tidemark was developed on Apple Silicon. Building from source on an Intel Mac is untested, but should work.

```sh
git clone https://github.com/Sciencentistguy/tidemark.git
cd tidemark
scripts/bundle.sh                # builds build/Tidemark.app
```

Move `Tidemark.app` to `/Applications` before turning on "Open at login". The app is signed ad hoc unless
`CODESIGN_IDENTITY` is set.

### With Nix

This repo is a flake. To try it without installing:

```sh
nix run github:Sciencentistguy/tidemark
```

To build it using nix:
```sh
nix build github:Sciencentistguy/tidemark
```

To install it with nix-darwin, add the flake as an input and `inputs.tidemark.packages.aarch64-darwin.tidemark` to
`environment.systemPackages`.

Turn on "Open at login" only in an installed copy outside the Nix store, such as the one nix-darwin puts in
`/Applications/Nix Apps`. macOS ties the login item to the signature of the copy that registered it, so registering a
copy started with `nix run` can stop the installed one from opening at login. The setting is disabled in copies that run
from the store.

<details>
<summary>Signing the Nix build with your own identity</summary>

The Nix build is signed ad hoc, so its signature changes with every build. The bundle is self-contained, so a copy of it
outside the store can be signed again with a lasting identity:

```sh
nix build                        # builds result/Applications/Tidemark.app
cp -R result/Applications/Tidemark.app . && chmod -R u+w Tidemark.app
codesign --force --deep --preserve-metadata=entitlements,flags --sign "My Identity" Tidemark.app
```

</details>

## Limitations

- History is kept in memory, so it restarts with the app.
- There is no weather, fan control, or public IP address lookup.
- Temperatures use a private interface, which could break in a future macOS update.

## Development

```sh
scripts/swiftpm.sh test          # runs the tests
```

To check the interface without opening it, render every view to PNG files using live data:

```sh
build/Tidemark.app/Contents/MacOS/Tidemark --render-previews previews
```

### Design

- `CSensors` is a small Rust library for the SMC and the private HID temperature interface. Swift calls it through a C
  header. `scripts/swiftpm.sh` builds it before running SwiftPM, so use that rather than `swift build`.
- `TidemarkCore` holds the readers, history, and formatting. `SystemSampler` is an actor that owns the
  readers, and samples only the monitors that are visible. While a dropdown is closed,
  its details are refreshed every 30 seconds, because only the menu bar figures need to be current.
- `Tidemark` is the app. AppKit manages the menu bar items, and SwiftUI draws the dropdowns and settings.

Top processes come from `/usr/bin/top`, which runs only while the CPU or memory dropdown is open. An ordinary app cannot
read other users' processes itself.

## Credits

This app was *inspired* by iStat Menus, but is entirely separate: it has its own code and artwork, and is not affiliated
with Bjango.

## Licence

[MPL-2.0](LICENCE)
