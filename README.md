<p align="center">
  <img src="assets/icon/appicon.png" width="104" alt="Stoppdoom plant mascot" />
</p>

<h1 align="center">Stoppdoom</h1>
<p align="center"><strong>Your feed is infinite. Your time isn't.</strong></p>
<p align="center"><sub>ANDROID &nbsp;·&nbsp; V1.0.0 BETA</sub></p>

<p align="center">
  <a href="https://github.com/jaybhakre/stoppdoom/releases"><strong>Download the beta APK</strong></a>
  &nbsp;·&nbsp; <a href="#features">Features</a>
  &nbsp;·&nbsp; <a href="#support--license">Support</a>
</p>

## About

Stoppdoom helps you track Instagram Reels and YouTube Shorts, set limits, and take mindful breaks. It’s free, works offline, and keeps usage history on your device without accounts, ads, or cloud tracking.

## Screenshots

### Adaptive Home palettes

<p align="center">
  <img src="readme-content/app_screenshots/pixel_frame_20261206_013237.png" width="22%" alt="Home with sage colours and a resting mascot" />
  <img src="readme-content/app_screenshots/pixel_frame_20261206_013229.png" width="22%" alt="Home with warm yellow colours and a half-used daily budget" />
  <img src="readme-content/app_screenshots/pixel_frame_20261206_013249.png" width="22%" alt="Home with purple colours and a nearly exhausted daily budget" />
  <img src="readme-content/app_screenshots/pixel_frame_20261206_013259.png" width="22%" alt="Home with pink colours and an exceeded daily budget" />
  <br />
  <sub>Healthy · Tired · Exhausted · Over budget</sub>
</p>

### App highlights

<p align="center">
  <img src="readme-content/app_screenshots/pixel_frame_20261206_025340.png" width="22%" alt="Expanded Doom Island overlay in dark theme showing recorded views, budget, and session time" />
  <img src="readme-content/app_screenshots/pixel_frame_20261206_023732.png" width="22%" alt="Insights with a daily chart and peak scrolling hour" />
  <img src="readme-content/app_screenshots/pixel_frame_20261206_023817.png" width="22%" alt="Time limits and pause points for selected apps" />
  <br />
  <sub>Doom Island · Insights · App limits</sub>
</p>

<p align="center">
  <img src="readme-content/app_screenshots/pixel_frame_20261206_023647.png" width="22%" alt="Doom Sounds controls in light theme" />
  <img src="readme-content/app_screenshots/pixel_frame_20261206_023715.png" width="22%" alt="Time dashboard with completed years, a countdown, and a monthly calendar" />
  <img src="readme-content/app_screenshots/pixel_frame_20261206_023839.png" width="22%" alt="Dark Android widgets for videos, scrolling time, longest session, and time left today" />
  <br />
  <sub>Doom Sounds · Time dashboard · Widgets</sub>
</p>

## Features

- **Feed tracking** for Instagram Reels and YouTube Shorts, including views and active scrolling time.
- **Doom Island** shows the running count, remaining budget, and session time with a reactive mascot.
- **Daily limits** for scrolling budgets and selected apps’ usage time.
- **Doom Sounds** with bundled cues, local audio imports, and optional haptics.
- **Pause Points** when opening an app or feed or during use, with exercises such as guided breathing.
- **Insights** with daily, weekly, and monthly trends and feed filters.
- **Time dashboard** with optional completed years, year and month views, and a daily countdown.
- **Adaptive palettes** that follow the mascot in light and dark themes.
- **Android widgets** for videos today, scrolling time, longest session, and time left today.
- **Local data controls** for CSV export and history reset.

## Tech stack

**Flutter & Dart** for the interface · **Kotlin & Android Accessibility Service** for tracking and interventions · **Room** for local storage

## Architecture

```mermaid
flowchart TD
    tracking("Android Accessibility Service") --> history("Session processing<br/>History repository")
    history <--> storage[("Room database")]
    history --> bridge("Flutter bridge") --> dashboard("Dashboard & insights")
    history --> overlays("Doom Island & pauses")
    history --> widgets("Android widgets")

    classDef core fill:#DFE9D6,stroke:#68815A,color:#172617,stroke-width:1.5px
    classDef data fill:#EEF2E8,stroke:#87957E,color:#20291D,stroke-width:1.5px
    classDef output fill:#F4F5F1,stroke:#959C90,color:#272D25,stroke-width:1.5px
    class tracking,history core
    class storage data
    class bridge,dashboard,overlays,widgets output
    linkStyle default stroke:#788571,stroke-width:1.5px
```

## Installation

Requires **Android 7.0+ (API 24+)**. Download the signed APK asset from [GitHub Releases](https://github.com/jaybhakre/stoppdoom/releases).

### Installation via ADB

1. Download and extract [Android SDK Platform Tools](https://developer.android.com/tools/releases/platform-tools) for your computer. Put `Stoppdoom-1.0.0-beta.2.apk` in the extracted `platform-tools` folder.
2. On your phone, enable **Developer options** (usually by tapping **Build number** seven times under **About phone**), then turn on **USB debugging**. Connect the phone over USB, unlock it, and approve the debugging prompt for your computer. [Android’s ADB guide](https://developer.android.com/tools/adb#Enabling)
3. Open a terminal in `platform-tools`. Run the first command and confirm your phone is listed as `device`, then run the second command to install.

   **Windows (PowerShell)**

   ```powershell
   .\adb.exe devices
   .\adb.exe install -r Stoppdoom-1.0.0-beta.2.apk
   ```

   **Linux and macOS (Terminal)**

   ```sh
   ./adb devices
   ./adb install -r Stoppdoom-1.0.0-beta.2.apk
   ```

   If ADB is already on your `PATH`, use `adb devices` and `adb install -r Stoppdoom-1.0.0-beta.2.apk` from the folder containing the APK.

4. After installation, turn **USB debugging** off in Developer options.

### First-time setup

Android restricts sensitive permissions for some sideloaded apps as a security precaution. Stoppdoom uses Accessibility to count short-form video views and display interventions you configure. If Accessibility is already available, skip steps 1–4. Menu names and locations can vary by Android version and manufacturer. [Android’s guide to restricted settings](https://support.google.com/android/answer/12623953)

If Android restricts Accessibility for Stoppdoom, follow these steps after installing the APK and before opening the app:

1. Open **Settings → Apps → See all apps**.
2. Select **Stoppdoom**.
3. Tap the **three-dot menu** in the top-right corner.
4. Select **Allow restricted settings** and authenticate if prompted.
5. Open Stoppdoom and start onboarding.
6. Review the Accessibility disclosure. If you agree, enable the service in Android Settings, then return to Stoppdoom to finish onboarding.

Keep Play Protect enabled. A Play Protect appeal is pending. [Stoppdoom privacy policy](https://jaybhakre.github.io/stoppdoom/privacy/)

### Standard installation

1. Open the signed APK on your Android device and follow the install prompt.
2. Open Stoppdoom and enable its **Accessibility service** when prompted to track supported feeds.
3. Grant **Usage Access** if you want app time measurement and limits.
4. Choose your feeds and budgets, then confirm tracking is active on **Home**.

If you’re replacing an earlier debug build, Android requires you to uninstall it first. Export any history you want to keep before uninstalling.

## Known beta issues

- View counts may be too high or too low depending on the app version, Android version, and device.
- YouTube Picture-in-Picture can interfere with Pause Points. Disable YouTube’s PiP permission in Android Settings as a workaround. [YouTube’s PiP guide](https://support.google.com/youtube/answer/7552722)
- Minor layout or animation glitches may occur on some devices.

## Roadmap

Priorities may change based on community feedback.

- [ ] More customizable home-screen widgets
- [ ] Additional short-form video platform support
- [ ] Daily app opening limits
- [ ] More mindfulness exercises and pause points
- [ ] Advanced scrolling insights and weekly summaries
- [ ] Additional personalization options
- [ ] Improved tracking accuracy and device compatibility
- [ ] Multilingual support
- [ ] F-Droid availability

## Support & license

[Feedback and bug reports](https://tally.so/r/ArL1Ky) · [Buy Me a Coffee](https://buymeacoffee.com/stoppdoom) · [Kulhad (UPI in India)](https://kulhad.co/stoppdoom)

The repository does not specify an app-wide license. Inter is distributed under the SIL Open Font License 1.1. [Bundled Inter license](assets/fonts/OFL.txt)
