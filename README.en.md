<p align="right"><a href="README.md">Русский</a> | <b>English</b></p>

<p align="center">
  <img src="docs/icon.png" width="128" alt="">
  <h1 align="center">Telemost for Calendar</h1>
  <p align="center">Yandex Telemost meeting links right from macOS Calendar, with one pick in the video call field.</p>
</p>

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
  <img src="https://img.shields.io/github/downloads/roddylab/telemost-calendar/total" alt="Downloads">
  <img src="https://img.shields.io/github/license/roddylab/telemost-calendar" alt="License">
</p>

## Why

Yandex Telemost cannot create a meeting from macOS Calendar: its button exists only in Yandex Calendar and Outlook, and Apple Calendar's video call field offers only FaceTime. Most of our company works on Macs and plans meetings in Calendar, and copying links by hand got old. So this extension adds Yandex Telemost to that field: pick it, and the event gets a new meeting link.

## Install

1. Download `TelemostCalendar.dmg` with the button above.
2. Open the DMG and drag Telemost for Calendar to Applications.
3. Open the app once and click Sign in with Yandex.

The app does not need to stay open: Calendar starts the extension itself when you choose Yandex Telemost.

## Use

1. Create an event in Calendar.
2. Click the Location or Video Call field and choose Yandex Telemost.
3. The event gets a meeting link (for Yandex 360 accounts it looks like `https://telemost.360.yandex.ru/j/…`), a Join button and SIP details.

Every pick creates a new meeting, even if the event is not saved afterwards. That is harmless: empty meetings bother no one.

The app lets you choose the waiting room for new meetings: as set by the organization, off, for guests only, or for everyone except organizers.

## Requirements

- macOS 13 Ventura or later.
- **A work account of Yandex 360 for Business.** Personal Yandex accounts do not work: the Telemost API answers them with `ApiRestrictedToOrganizations`.

## Privacy

- The Yandex token is kept only in your Mac's keychain, in a group shared by the app and its extension.
- The app talks only to `oauth.yandex.ru` (sign-in), `cloud-api.yandex.net` (creating meetings) and `login.yandex.ru` (the account name shown in the app).
- It collects nothing, sends no analytics and never reads calendar events: Calendar itself writes the link into the event.
- You can revoke access in your Yandex account under Security → Devices and access.

## Troubleshooting

**Yandex Telemost is missing from the video call menu.** The app must be in Applications and opened at least once. Restart Calendar. To check that macOS sees the extension, run in Terminal:

```bash
pluginkit -m -p com.apple.calendar.virtualconference
```

**Calendar says the request timed out.** Calendar shows this for any extension error. If the cause is sign-in or the account type, Telemost for Calendar opens and explains what to do. If it does not open, check the internet connection and click Try Again.

**"Telemost meetings can only be created by Yandex 360 for Business accounts".** You signed in with a personal account. Sign out and sign in with your work account.

**"Your sign-in has expired or access was revoked".** Open the app and sign in again. The app refreshes the token in advance, but a revoked access or a long break needs a new sign-in.

## Build from source

You need Xcode 16 or later and an Apple Developer account.

1. Register your own OAuth app at [oauth.yandex.ru](https://oauth.yandex.ru/client/new): platform "Web services", Redirect URI `telemostcal://oauth`, right `telemost-api:conferences.create`. The "Access to login, first and last name" right is optional: with it the app shows who is signed in. No client secret is needed; sign-in uses PKCE.
2. Copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig` and set your `client_id`, development team and, if needed, your own identifiers.
3. Open `TelemostCalendar.xcodeproj` and run the `TelemostCalendar` scheme, or build from Terminal:

```bash
xcodebuild -project TelemostCalendar.xcodeproj -scheme TelemostCalendar -configuration Debug -allowProvisioningUpdates build
```

The app and the extension keep the token in a shared keychain access group, which needs a provisioning profile; Xcode creates one with automatic signing. Without a profile, set `TM_KEYCHAIN_SHARING = NO` in `Config/Local.xcconfig`: the token is then kept in a file in the app group container.

Tests of the shared package:

```bash
swift test --package-path Packages/TelemostKit
```

The project structure lives in `project.yml` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)). Run `xcodegen generate` after structural changes; code changes do not need XcodeGen. `scripts/make-icon.swift` draws the icon and the DMG artwork.

### Releases

A `vX.Y.Z` tag runs `.github/workflows/release.yml`: it builds a Developer ID signed DMG (`scripts/build-dmg.sh`), notarizes it (`scripts/notarize.sh`) and publishes it to GitHub Releases as `TelemostCalendar.dmg`. The required secrets are listed at the top of `release.yml`.

## Disclaimer

Unofficial app, not affiliated with Yandex. Yandex and Telemost are trademarks of their owners.

[MIT](LICENSE) License.
