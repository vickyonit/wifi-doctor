# WiFi Doctor

[![Build](https://github.com/vickyonit/wifi-doctor/actions/workflows/ci.yml/badge.svg)](https://github.com/vickyonit/wifi-doctor/actions/workflows/ci.yml)

A macOS app that tells you, in plain words, why your Wi‑Fi is slow, and walks you through fixing it.

![WiFi Doctor showing a slow connection and what to fix](docs/overview.png)

It came out of fixing my own slow home Wi‑Fi, from about 20 Mbps to about 180 Mbps without new hardware: [My Wi‑Fi was slow 15 feet from the router. Here is what actually fixed it.](https://vigneshx.com/blog/14-fixing-my-home-wifi-with-a-coding-agent/)

Website: https://vickyonit.github.io/wifi-doctor/

How-to guides, one per problem, with screenshots: https://vickyonit.github.io/wifi-doctor/guides.html

## What it does

It lives in the menu bar. The icon is the app icon's mark (Wi‑Fi arcs over a pulse line), so it isn't confused with the system Wi‑Fi menu, and it shows a dot when something needs attention. Click it for a popup with everything below; there's no separate window.

**Tells you whether your Wi‑Fi is OK, and the one thing to fix first.** The popup leads with a verdict and the main cause, not a wall of numbers. It recognises:

- A neighbour on your channel (high background noise)
- A weak signal where you sit
- Old WPA/TKIP security, which caps Wi‑Fi at 54 Mbps
- A link stuck at 54 Mbps on a good signal (WMM turned off)
- Being on 2.4 GHz when 5 GHz would be faster

**Walks you through the fix.** **Fix This** opens numbered steps, a button that opens your router's settings (or the Mac's Wi‑Fi settings), and **Check Again**, which measures again and shows before and after, for example "Above noise: 10 dB → 18 dB". A fix in progress stays where you left it while you're off changing router settings.

![Step-by-step fix for a crowded channel](docs/fix.png)

**Shows the detail when you want it.** Connection readings, nearby networks by channel with the best channel nearby, and speed tests with history, each one click away under Details. Channel advice accounts for wide 80 and 160 MHz channels and warns about radar-shared channels, which some mesh units can't use.

## Install

Download [`WiFi-Doctor.zip`](https://github.com/vickyonit/wifi-doctor/releases/latest/download/WiFi-Doctor.zip) from the latest release, unzip, and move **WiFi Doctor** to Applications.

The app isn't notarized by Apple yet, so the first time macOS will refuse to open it. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to WiFi Doctor. Or build it yourself (below).

Needs macOS 14 Sonoma or later, on Apple silicon or Intel.

## Privacy

- Wi‑Fi readings and test history stay on your Mac (`~/Library/Application Support/WiFi Doctor/history.json`).
- The speed test is the one built into macOS (`networkQuality`) and connects to Apple's test servers.
- macOS hides Wi‑Fi network names from apps without location permission. WiFi Doctor works without it; with it, it can tell your own router and mesh units apart from neighbours. It never reads your location.
- It never changes router settings. It tells you what to change.

## Build from source

Needs the Swift command-line tools (`xcode-select --install`). Xcode isn't required.

```sh
./scripts/build-app.sh          # runs the checks, then builds and signs build/WiFi Doctor.app
./scripts/build-app.sh --zip    # also packages build/WiFi-Doctor-<version>.zip
open "build/WiFi Doctor.app"
```

`swift scripts/make-icon.swift` regenerates the app icon.

Flags for demos and screenshots: `--simulate slow` (the slow connection from the blog post), `--appearance light|dark`, `--route fix|connection|networks|speed`, `--window` (show the popup's content in a normal window, for screenshots), `--test-now`, `--log` (print opened URLs).

## Checks

```sh
swift run core-checks
```

All the rules (diagnosis, channel overlap and advice, fix steps, before/after checks, speed test parsing) live in `Sources/WiFiDoctorCore`, with no system calls, so they're checked offline against real readings: the slow connection the blog post started from, each fix along the way, and the final mesh setup. XCTest and Swift Testing need Xcode, so `core-checks` is a small runner of its own.

## Layout

- `Sources/WiFiDoctorCore`: models, diagnosis, channel maths and advice, fix guides, speed test parsing and history.
- `Sources/WiFiDoctor`: the app. Menu bar icon and popup (overview, fix steps, connection, nearby networks, speed), CoreWLAN readings, speed test process.
- `Sources/CoreChecks`: offline checks for the core.
- `scripts/`: app bundle build and icon rendering.
- `docs/`: the GitHub Pages site.

## Limits

- Some internet providers lock router settings such as the channel. The fix guides say so and suggest asking the provider.
- With network names hidden, networks on exactly your channel and width are assumed to be your own router and mesh, so a neighbour on that exact channel is left out too.
- The release is signed ad hoc, not with a Developer ID, so macOS asks for confirmation the first time.

## License

Apache License 2.0. See [LICENSE](LICENSE).
