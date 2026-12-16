<p align="right"><a href="README.md">Русский</a> | <b>English</b></p>

<p align="center"><img src="docs/icon.png" width="112" alt=""></p>

<h1 align="center">Yandex Telemost integration for macOS Calendar</h1>

<p align="center">Adds Yandex Telemost to the video call field in macOS Calendar. Pick it, and the event gets a link to a new meeting.</p>

<p align="center">
  <a href="https://github.com/roddylab/telemost-calendar/releases/latest/download/TelemostCalendar.dmg">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/download-dark-en.svg">
      <img src="docs/download-light-en.svg" alt="Download for macOS" height="56">
    </picture>
  </a>
</p>

<p align="center">
  <img src="https://img.shields.io/github/v/release/roddylab/telemost-calendar" alt="Release">
  <img src="https://img.shields.io/badge/macOS-13%2B-black" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%7C%20Intel-universal-blue" alt="Apple Silicon and Intel">
  <img src="https://img.shields.io/github/license/roddylab/telemost-calendar" alt="MIT license">
</p>

<p align="center">
  <img src="docs/calendar-menu.png" width="376" alt="Calendar video call menu: None, FaceTime, Yandex Telemost">
</p>

<sub>Screenshots are from Calendar with the Russian interface.</sub>

## How it works

1. Open the Yandex Telemost integration for macOS Calendar app and sign in with a Yandex 360 work account.
2. In a Calendar event, click the camera icon in the Location or Video Call field and choose Yandex Telemost.
3. Calendar gets a new meeting: the event shows the link, an Open button and SIP dial-in details.

<p align="center">
  <img src="docs/calendar-event.png" width="390" alt="Event with a Telemost meeting link and SIP details">
</p>

Once you are signed in, you can quit the app: Calendar starts the extension itself. Keep the app installed, as the extension lives inside it. The app lets you choose the waiting room setting for new meetings.

## Requirements

- macOS 13 Ventura or later on an Apple Silicon or Intel Mac: the build is universal.
- A Yandex 360 for Business work account. For personal accounts the Telemost API returns `ApiRestrictedToOrganizations`.

## Install

1. Download `TelemostCalendar.dmg` with the button above or from [Releases](https://github.com/roddylab/telemost-calendar/releases).
2. Open the DMG and drag Yandex Telemost integration for macOS Calendar to Applications.
3. Open the app and click Sign in with Yandex.

The app is signed with Developer ID and notarized by Apple, so macOS opens it without warnings.

## Privacy

The Yandex token stays on your Mac, and only the app and its extension can read it. The app talks only to `oauth.yandex.ru`, `cloud-api.yandex.net` and `login.yandex.ru`, sends no analytics and does not read your calendar events. You can revoke access in your Yandex account under Security, then Devices and access.

## Troubleshooting

**Yandex Telemost is missing from the menu.** Open the app at least once and restart Calendar. To check that macOS sees the extension:

```bash
pluginkit -m -p com.apple.calendar.virtualconference
```

**Calendar says the request timed out.** Calendar shows this for any extension error. If the cause is sign-in or the account type, the app opens right away and explains what to do. Otherwise check your connection and click Retry.

## Development

To build from source (Xcode 16 or later), copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig`, put your development team (`DEVELOPMENT_TEAM`) in it and run:

```bash
xcodebuild -project TelemostCalendar.xcodeproj -scheme TelemostCalendar -configuration Release -derivedDataPath build build
```

Tests: `swift test --package-path Packages/TelemostKit`. The project structure lives in `project.yml` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)). Releases are built on a Mac: `scripts/build-dmg.sh` signs the DMG with a Developer ID certificate, `scripts/notarize.sh` notarizes it, then `gh release create vX.Y.Z` publishes the DMG with the notes from CHANGELOG. In GitHub Actions the same build runs only by hand (`.github/workflows/release.yml`).

## Disclaimer

Unofficial app, not affiliated with Yandex. Yandex and Telemost are trademarks of their owners. [MIT](LICENSE) license.
