# sTwin releases

The public packages of **sTwin**: a warehouse or store floor plan as a detailed 3D scene, in web pages and native apps.
The source is private; every release is written here by sTwin's release (do not edit by hand).
Documentation: https://open.superroute.ca/developer/stwin

| Platform | Package |
|---|---|
| Web, Web Component, React | npm `@superrouteca/stwin` |
| React Native | npm `@superrouteca/stwin-react-native` |
| Flutter (Android, iOS, macOS) | pub.dev `stwin_flutter` |
| iOS and macOS | Swift package `STwin` in this repository |
| Android | Maven `ca.superroute:stwin` in `maven/` of this repository |
| Windows (.NET 8, Windows Forms) | NuGet `Superroute.STwin` |
| Linux (.NET 8, GTK 3) | NuGet `Superroute.STwin.Gtk` |

Each version is a tag and a release; the npm, NuGet and Flutter packages are also files of the release, with
`SHA256SUMS`.

## iOS and macOS

```swift
// Package.swift
.package(url: "https://github.com/Goodneo-Solutions/stwin-releases", from: "0.1.1")
// target dependency
.product(name: "STwin", package: "stwin-releases")
```

iOS 16+, macOS 13+.

## Android

```kotlin
// settings.gradle.kts
dependencyResolutionManagement { repositories { maven("https://goodneo-solutions.github.io/stwin-releases/maven") } }
// build.gradle.kts
implementation("ca.superroute:stwin:0.1.1")
```

API 26 or later.

## License

Superroute SDK License (`LICENSE`). Third-party notices are in `three.LICENSE` inside each package.
