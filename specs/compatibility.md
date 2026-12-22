# Compatibility

## Goal

Define supported language and platform versions.

## Decisions

### Swift package

| Item | Minimum |
|---|---|
| `swift-tools-version` | 6.0 |
| Language mode | Swift 6 (strict concurrency) |
| macOS | 13 |
| iOS / iPadOS | 16 |
| tvOS | 16 |
| watchOS | 9 |
| visionOS | 1 |
| Linux | Ubuntu 22.04 and 24.04 with Swift 6.0 or newer |

- `Package.swift` lives at the repository root, because Swift Package Manager resolves remote
  packages only from the root. Sources stay in `swift/Sources/OpenHolidaysKit`, tests in
  `swift/Tests/OpenHolidaysKitTests`.
- Tests use the `swift-testing` framework (`import Testing`).
- CI runs `swift test` on `macos-latest` and on `ubuntu-latest` in an official `swift:6.x`
  container.

### Kotlin library (planned, not part of the first release)

| Item | Minimum |
|---|---|
| Kotlin | 2.0 |
| JVM | 17 |
| Android | API 26 |

## Non-Goals

- No broad legacy platform support.
- No app-specific deployment target decisions in this project.

## Open Questions

- Kotlin/Native and JS targets: wanted at all?

## Verify

- CI runs on the documented Swift toolchain on macOS and Linux.
- README links to this matrix.
