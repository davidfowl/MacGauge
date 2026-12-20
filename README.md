<p align="center"><img src="docs/icon.png" width="112" alt=""></p>
<h1 align="center">MacGauge</h1>
<p align="center">A native macOS menu bar monitor for Apple silicon.</p>
<p align="center">
  <a href="https://github.com/davidfowl/MacGauge/actions/workflows/build.yml"><img src="https://github.com/davidfowl/MacGauge/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
</p>

Pin the readings you care about in the menu bar. Click the waveform to see what changed over the last minute, check memory pressure, or find out whether your Wi-Fi signal is weak.

MacGauge is built with SwiftUI and AppKit. It uses system frameworks, keeps the last 30 samples in memory, and sends no telemetry.

<p align="center">
  <img src="docs/trends.png" width="352" alt="Trends view with one-minute charts and expanded memory details" valign="top">
  <img src="docs/compact.png" width="300" alt="Compact view with current readings" valign="top">
</p>

*Native app views captured with sample readings.*

## Build and run

You need an Apple silicon Mac with macOS 14 or later and Xcode 27 or later with the macOS SDK.

```sh
git clone https://github.com/davidfowl/MacGauge.git
cd MacGauge
./build.sh
open MacGauge.app
```

Look for the waveform and CPU percentage in the menu bar. MacGauge has no Dock icon. To keep it installed, quit it, move **MacGauge.app** to Applications, and open it there.

## Make it yours

<img align="right" src="docs/settings.png" width="245" alt="Menu bar choices and launch at login setting">

- **Gear** — choose up to three readings, or clear all selections for an icon alone. Turn on **Launch at login** if you want MacGauge to start with your Mac.
- **List or chart button** — switch between compact readings and trends.
- **Memory** — expand app, wired, and compressed memory, cached files, and swap. The colored dot shows system pressure independently of the percentage used.
- **Wi-Fi** — expand signal and noise measurements, channel, band, and transmit rate. A less negative signal in dBm is stronger.
- **Activity Monitor** — investigate individual processes.

<br clear="right">

## Reading the numbers

Samples refresh roughly every two seconds. CPU, GPU, memory, and download graphs scale to recent values. Wi-Fi uses a fixed scale. The thermal indicator shows the system's thermal state.

Memory figures are estimates from virtual memory counters. Cached files and swap are separate from the used total. Storage shows available space on the data volume, which may differ from Finder's estimate. Network speed sums active `en*` interfaces. Wi-Fi transmit rate is the link rate to the access point.

Some drivers omit GPU statistics, and macOS may restrict Wi-Fi, pressure, or swap readings. Missing values appear as a dash or a status message.

## Development

Open `MacGauge.xcodeproj` in Xcode 27 and use **⌘R** to run or **⌘U** to test. The JSON project uses synchronized folders for `MacGauge/` and `Tests/`, so adding Swift files needs no script changes.

Run `./test.sh` for memory, Wi-Fi, menu preferences, and native layout checks. The layout checks use a macOS graphical session. Run `./test.sh --screenshots` to refresh the README images. The icon is bundled. Only regenerating it with `./Assets/icon.sh` requires `rsvg-convert` from librsvg.

[GitHub Actions](.github/workflows/build.yml) builds and tests pull requests and pushes to main. A version tag such as `v0.1.0` also creates a draft release containing the Apple silicon app ZIP and its SHA-256 checksum. Builds are ad hoc signed and have no Apple notarization. Building locally is recommended.

[MIT license](LICENSE)
