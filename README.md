# Kromka

**English** · [Русский](README.ru.md)

Kromka is a native macOS sidebar. Hover halfway down the left edge of your screen to open a project, see your next meeting or check for unpushed commits. Move the pointer away and the panel hides. You can also open it from the menu bar.

[**Download for Mac**](https://github.com/toxakrotoff-ship-it/Kromka/releases/latest/download/Kromka-macOS-universal.zip) · [Install](#installation) · [User guide](https://toxakrotoff-ship-it.github.io/Kromka/guide/en/) · [Releases and checksums](https://github.com/toxakrotoff-ship-it/Kromka/releases)

[![Kromka Home and Tools with sample data](docs/preview.jpg)](https://toxakrotoff-ship-it.github.io/Kromka/?lang=en)

- **[Pocket](https://toxakrotoff-ship-it.github.io/Kromka/guide/en/#pocket)** opens when you drag files to the screen edge. Press **⌃⌥⌘K** to open it or **⌃⌥⌘V** to add the clipboard contents. [Keyboard shortcuts](https://toxakrotoff-ship-it.github.io/Kromka/guide/en/#modes).
- **[Projects](https://toxakrotoff-ship-it.github.io/Kromka/guide/en/#projects)** lets you save the next step and reopen your chosen apps, folders and links in one click. Choose **… → Projects** to get started.
- **Home** brings together app and folder shortcuts, calendar events, playback controls, tasks and Mac usage. Try entering `Call tomorrow at 15:00 30 minutes before #Demo`. Kromka schedules a reminder for 14:30.
- **Tools** shows clipboard history, Git changes, HTTPS and SSH status, and Bluetooth battery levels.
- **Appearance** opens when you click the clock. Choose a theme, reorder widgets, change their size or hide the ones you don't use.

Kromka follows the first supported language in your macOS preferences and defaults to English if neither English nor Russian is listed. Choose **Language** in the menu bar or click the clock and open **Panel → Language**. The change takes effect immediately and persists across launches. Quick entry accepts both languages regardless of your selection.

<a name="english"></a>
<a name="установка"></a>

## Installation

Requires **macOS 14 Sonoma or later**. One download works on Apple Silicon and Intel. You can install the release without Xcode or a developer account. [Установка на русском](README.ru.md#установка)

### Homebrew

```sh
brew install --cask toxakrotoff-ship-it/tap/kromka
```

Homebrew adds the [project tap](https://github.com/toxakrotoff-ship-it/homebrew-tap) and checks the archive against its SHA-256 checksum. If you already installed the ZIP and want to switch, quit Kromka and move the old copy out of Applications for safekeeping. Both installation methods include automatic updates.

### ZIP

1. Download `Kromka-macOS-universal.zip` and `SHA256SUMS` from the **same [release](https://github.com/toxakrotoff-ship-it/Kromka/releases/latest)**. Save both to Downloads.
2. Before extracting the ZIP, run the following in Terminal and check that the result is `Kromka-macOS-universal.zip: OK`.

   ```sh
   cd ~/Downloads
   shasum -a 256 -c SHA256SUMS
   ```

3. Extract the ZIP and drag **Кромка.app** to **Applications**.

### First launch

Open Kromka from Applications. Look for the sidebar icon in the menu bar. Kromka has no Dock icon. To start it when you sign in, add it to Login Items in macOS.

Release builds use an ad hoc signature. They have no Apple Developer ID or notarization, so the signature alone does not identify the publisher. If macOS cannot verify the developer, dismiss the alert. If you trust the source and have verified the download, open **System Settings → Privacy & Security** and choose **Open Anyway** for Kromka. See [Apple’s instructions](https://support.apple.com/en-us/102445). Your organisation may restrict this option on a managed Mac.

**Stop if the checksum fails or macOS reports damage or malware.** Keep Gatekeeper enabled.

## Updates

Since 2.1.0, ZIP and Homebrew releases check GitHub for a stable update once a day while Kromka is running. [Sparkle](https://sparkle-project.org/) downloads it in the background and installs it when you quit normally. macOS may ask for additional permissions. Kromka checks the signatures of both the update feed and the archive and skips installation if verification fails.

The menu bar shows the running version and three controls.

| Menu item | What it does |
| --- | --- |
| **Check for Updates…** | Check for a release and install it manually. |
| **Check Automatically** | Turn background checks on or off. |
| **Install on Quit** | Turn this off to confirm each installation. |

If you use 2.0.3 or earlier, replace the app manually once or upgrade through Homebrew. A change in signing identity may cause macOS to ask for permissions or Keychain access again.

To manage updates exclusively through Homebrew, turn off automatic checks in Kromka, quit it and run the following commands. The cask declares `auto_updates true`, so use `--greedy` with its name.

```sh
brew update
brew upgrade --cask --greedy toxakrotoff-ship-it/tap/kromka
```

Homebrew tracks installations separately. After a Sparkle update, check the version in Kromka’s menu.

## Data and permissions

- **Tasks and shortcuts** stay on your Mac. Calendar access and notifications are optional. macOS requires full calendar access to read events. Kromka does not modify them.
- **Clipboard history** is off by default. Click ▶ in **Tools → Clipboard** to record new items. Kromka encrypts pinned items locally and keeps the key in Keychain. Pause recording before copying sensitive data. The filter can miss secrets.
- **Projects, sites and SSH favourites** start empty. With monitoring enabled, Kromka checks the sites and selected SSH ports every five minutes. It reads profiles from your local SSH configuration.
- **Codex / ChatGPT** uses your installed Codex CLI and its signed-in account. Hide the widget under **Appearance → Panel**.
- **Media and paste controls** may need Accessibility permission. Install [media-control](https://github.com/ungive/media-control) for track details and seeking.

## Build from source

Install [Xcode](https://developer.apple.com/xcode/) with the macOS 26 SDK or later and open it once to install its components. The SDK is required to compile the glass effect. Kromka uses a fallback on macOS 14 and 15.

```sh
git clone https://github.com/toxakrotoff-ship-it/Kromka.git
cd Kromka
./build.command
open -R "build/Кромка.app"
```

The script runs tests, generates the icon, builds for your Mac and verifies the signature. Finder selects the resulting app. Drag it to Applications to install it. The script leaves installed copies alone and moves previous build output to `build/previous.*`.

| Command | Result |
| --- | --- |
| `./build.command --test` | Run the core tests without opening the app. |
| `./build.command --universal` | Build a single app for arm64 and x86_64. |
| `./build.command --release` | Build a universal app with updates. The script downloads Sparkle 2.11.1 and checks its SHA-256. |
| `./build.command --qa` | Run window tests in an active desktop session and save screenshots to `build/qa/`. |
| `KROMKA_SIGN_IDENTITY="Apple Development" ./build.command` | Sign with your development certificate if available in Keychain. |

Default and `--universal` builds omit Sparkle so an automatic release update cannot replace your local changes. See [Publishing a signed release](https://toxakrotoff-ship-it.github.io/Kromka/guide/en/releases.html).

Keep the left edge of the screen clear for window tests. The tests use sample tasks and events. **Review screenshots before sharing** as they can include local metrics, device names and playback details.

### Project layout

- [Sources/Core](Sources/Core) contains models, task parsing, preferences and resource checks. The test build pairs it with [Tests/Unit](Tests/Unit).
- [Sources/App](Sources/App) contains the panel, SwiftUI widgets and macOS integrations. The QA build adds [Tests/UI](Tests/UI).
- [Sources/Updates](Sources/Updates) contains the release-only Sparkle integration.
- [Resources](Resources) and [scripts](scripts) contain app metadata, translations, icon generation and release packaging.

The [build script](build.command) discovers Swift files recursively under each source and test directory. Put new logic in the appropriate part of `Sources/Core` and SwiftUI views in `Sources/App`.

For a new label, call `tr("Текст")` and add its English translation to [Localizable.strings](Resources/en.lproj/Localizable.strings). The Russian text is the key and the fallback. When displaying a saved enum, translate its label and keep its stored `rawValue` unchanged.

The project uses [.swift-format](.swift-format). To format, lint and test from the repository root, run the following commands.

```sh
xcrun swift-format format --in-place --recursive Sources Tests scripts
xcrun swift-format lint --strict --recursive Sources Tests scripts
./build.command --test
```

## Feedback

[Report a bug or suggest a widget](https://github.com/toxakrotoff-ship-it/Kromka/issues) in English or Russian. Include the Kromka and macOS versions and steps to reproduce the issue. Hide calendar entries, clipboard contents and server names in screenshots.

## License

[MIT](LICENSE) · [Sparkle license and third-party notices](https://github.com/sparkle-project/Sparkle/blob/2.11.1/LICENSE)
