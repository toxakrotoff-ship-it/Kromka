# Using Kromka

**English** · [Русский](guide.ru.md) · [Installation and updates](../README.md#installation) · [Screenshots](https://toxakrotoff-ship-it.github.io/Kromka/?lang=en)

[Getting started](#getting-started) · [Tasks](#tasks) · [Reminders](#reminders) · [Clipboard](#clipboard) · [Developer tools](#developer-tools) · [Player](#player) · [Mac usage](#mac-usage) · [Codex and ChatGPT](#codex-and-chatgpt) · [Appearance](#appearance) · [Effects](#effects)

## Getting started

Move the pointer to the middle of the left edge of your display and hold it there briefly. When you move away, the panel hides after about half a second. It stays open while you type or edit shortcuts. Click **×** to hide it immediately.

To switch languages, choose **Language** from the menu bar or click the clock and choose **Panel → Language**. **Use macOS** follows the order of your preferred languages. macOS uses its own language settings for system permission prompts.

Choose **User Guide** from Kromka’s menu bar icon to open this guide in the current app language.

### Projects and the Now card

In version 3.0 choose **… → Projects**, add a folder and use the sliders beside it to enter your next step. Choose Finder, Cursor if installed, Terminal, your site and HTTPS links. Resume launches the selected resources, falling back to Finder if none are selected. SSH always requires a manual connection.

- Click a project name to filter tasks, or the small × next to it to return to all projects. New tasks belong to the selected project. An older task with no explicit assignment matches a tag only if the folder name is unique. Right-click a task title to change the assignment.
- The Now card shows a single action. Join a recognised meeting from five minutes before its start. Click a confirmed site outage to retry or use the card menu to create a task. Repeating that action reuses an existing open task for the same site. A task card starts a 25-minute focus session. Hide any suggestion until the panel closes from the card menu.
- **… → Search** finds tasks, saved folders and application shortcuts. Clipboard results require a query, active history and a visible clipboard widget.
- **Availability history** stores up to 80 confirmed site and SSH changes. Durations run from confirmation until the first successful check. There are no samples while monitoring is paused. Muting banners leaves history active.

### Pocket

Click the tray icon to the left of Home or choose **… → Pocket**. Drag one or more files to the selected screen edge at any height within the work area. Pocket appears immediately. Drop on the panel or at the edge itself. Files stay in their original location. Move away or cancel the drag to dismiss the preview. Hover with an empty pointer near the middle of the edge to see the regular panel.

- Click the dashed area to choose files in Finder, or the folder with a plus when Pocket has items. Recent downloads shows up to six items. macOS may ask for access to Downloads.
- Paste adds copied files, images or text even when clipboard history is off. Type a note or link and press Return. Your draft and up to 32 items stay in memory until you quit Kromka. Adding an item again moves it to the top.
- Drag an item to another app or click its copy icon. Use **…** on a row to remove the item, turn text into a task, or save a next step or HTTPS link to the selected project. Right-click clipboard entries to change text case, normalise spaces or add them to Pocket.
- Recognise text locally, copy images, or export PNG up to 4096 pixels or JPEG up to 1600. Pick a new file name when saving.
- Reveal files in Finder, copy them, or confirm a move to the selected project. ZIP accepts regular files with distinct names, excluding folders and symbolic links. AirDrop appears when the system service supports the selection.

### Modes and actions

Choose **… → Modes and actions**. Minimal, Personal, Work and Evening keep separate widget layouts. My panel restores your original layout. Choose either screen edge and a display for the next appearance.

Expand **Keyboard shortcuts** to switch global shortcuts on or off individually. If a combination is unavailable, the others still work.

- **⌃⌥⌘K** toggles Pocket.
- **⌃⌥⌘V** adds copied files, images or text and shows Pocket. Clipboard history can stay off.
- **⌃⌥⌘F** toggles search. **⌥⌘K** toggles the main panel. Both are optional.

The two Pocket shortcuts start enabled. Pocket, paste and search shortcuts pause in private mode and during focus sessions.

Enter an existing Apple Shortcut name. A separate toggle runs it whenever you resume any project. The Now card reports command completion. For external builds, choose an existing output file to monitor its modification date until you quit. A file change alone cannot establish build success.

**… → Focus** starts a 15, 25 or 50 minute timer for the first unfinished task. Right-click a specific task to focus on it. This leaves macOS Focus unchanged. **Private mode** conceals the panel contents and pauses clipboard capture. Click the crossed-out eye to return. System banners and monitoring remain active. **Audio devices** switches the system output and microphone.

### Pages and widgets

Use the buttons below the clock or swipe horizontally on the trackpad to switch between **Home** and **Tools**. The diagonal arrows enter **Mini Mode**, which keeps the clock, player and tasks. Click **All widgets** to return.

Click the clock, open **Panel** and select the page you want to edit.

| Control | Action |
| --- | --- |
| **≡** | Drag the widget to a new position. |
| **S**, **M** or **L** | Choose Compact, Normal or Large. |
| Chevron | Collapse or expand the widget. You can also click a collapsed heading to expand it. |
| Arrow in a square | Move the widget to the other page. |
| Switch | Show or hide the widget. |

Right-click a widget for more options. The panel fits its contents and leaves 10 points of clearance at the top and bottom of the available screen area. If the list is too long, scroll with a mouse wheel or trackpad. The thin scroll indicator fades when you stop. Kromka leaves your macOS scroll bar settings alone.

### Shortcuts and calendar

- Click a folder to open it in Finder, or hold **⌥ Option** while clicking to open it in Cursor.
- On **Home**, click the sliders button to edit shortcuts. Use **+** to add apps or folders and **−** to remove a shortcut. The original app or folder stays in place. Click the checkmark to finish.
- Click **Connect calendar** to see today’s ongoing and upcoming events. The S, M and L sizes show up to **1, 3 and 6 events** respectively. macOS requires full calendar access to read events. Kromka leaves them unchanged.

## Tasks

Type a task in **New task** and press **Return** or click **+**. Kromka saves tasks and shortcuts locally. Click the circle to complete a task. The trash button appears once a task is complete.

### Quick entry

Try `Call tomorrow at 15:00 30 minutes before #Demo`. This creates **Call**, tagged **Demo**, due tomorrow at 15:00 with a reminder at 14:30. Both English and Russian work in either interface language.

| Type | Example | Result |
| --- | --- | --- |
| Day | `Send invoice today` | All-day task due today. Also accepts `tomorrow` and `day after tomorrow`. |
| Date | `Renew pass 28.12 at 09:30` | 28 December at 09:30. Use `DD.MM` or `DD.MM.YYYY` and 24-hour time. |
| Relative time | `Check build in 20 minutes` | Due 20 minutes from now. Hours work too. |
| Priority and tag | `Fix checkout urgent #Shop` | High priority with the tag Shop. |
| Repeat | `Stand-up weekdays at 10:00` | Repeats Monday to Friday. You can also use `daily`, `weekly` or `monthly`. |
| Russian | `Созвон завтра в 15:00 за 30 минут #Demo` | Creates **Созвон** with the same schedule as the first example. |

If you already chose a due date with the calendar button, that selection takes precedence over dates and reminder times in the text.

### Due dates and editing

1. Click the calendar beside the input field or an existing task. Select **Today**, **Tomorrow** or a date in the calendar.
2. For an exact deadline, enable **Time** and set the hour and minute. Adjust **Remind me** if needed.
3. Click **Done**. For a new task, also press **Return** or click **+** to add it. **×** cancels the edit.
4. Click an existing due date to change it or choose **Remove date**.

An all-day task stays current until the end of the selected local day. A timed task becomes overdue at the specified minute. A red date and an exclamation mark identify overdue tasks until you complete them. Due dates stay in Kromka and do not create calendar events.

Click a task title to edit it, change its tag or priority, set a repeat schedule or add subtasks. Click the step count to expand the checklist. Drag the task text to reorder tasks.

A repeating task needs a due date. Completing it in the panel or from a notification advances it to the next occurrence and resets the checklist. To end the series, set **Repeat** to **None**, then complete the task.

## Reminders

Allow notifications when prompted. Use the bell in the **Tasks** heading to check permissions, sounds and banners. Focus settings can affect delivery. Reminders work without calendar access.

To test the banner and sound, choose **Test Notification** from Kromka’s menu bar icon. It sends a sample immediately without creating a task.

### Set a reminder

Open the task’s calendar and enable **Remind me**.

- **Timed tasks** default to **At due time**. Click it to choose 5, 15 or 60 minutes before the deadline. **Custom…** accepts anything from 0 minutes to 48 hours 59 minutes. Check the notification time at the bottom.
- **All-day tasks** default to 09:00. If 09:00 has already passed today, the editor suggests the next full hour or 23:59. You can set a different time.

Click **Done**. For a new task, press **Return** or click **+** as well. Older tasks use the same default times. If the reminder time has passed, choose a later one. Kromka does not send missed reminders retroactively.

Kromka schedules one local macOS notification per task. Rescheduling replaces the previous notification. Completing or deleting the task, removing its due date or turning off **Remind me** cancels it.

### Respond to a banner

Click the banner to open the task, or hover over it and open the actions menu.

- **Done** completes a one-off task and leaves it in the list. For a repeating task, it advances the due date.
- **In 10 minutes** schedules another alert without moving the deadline. You can snooze again from the next banner. Click the due date in Kromka to see when the alert will return.

Changing the deadline or reminder interval, disabling the reminder or completing the task cancels the snooze.

## Clipboard

History starts paused. On **Tools**, click **▶** in **Clipboard** to record new copies. Kromka remembers your choice after you quit. If macOS asks for paste access, choose whether to allow it. Pause recording or hide the widget to stop collecting new items.

| To do this | Use this control |
| --- | --- |
| Add the current clipboard or clear unpinned items | Open **…** and select **Add current clipboard** or **Clear unpinned items**. |
| Copy an item | Click it to copy plain text or an image. |
| Paste into the app you were using | Click **↩**. This may require Accessibility permission. |
| Find or delete an item | Search by text, or right-click an item and choose **Remove from history**. |
| Keep an item after quitting | Click the pin. Click again to unpin. |

The limits are 30 items and 40 MB in total, including pinned items. Unpinned items stay in memory until you quit. Kromka stores pinned items in an encrypted file on this Mac and keeps the key in macOS Keychain. It does not upload clipboard history.

**Pause recording before copying sensitive information.** The filter skips common password, key and code patterns and items marked confidential. It can miss secrets and does not read text inside screenshots.

## Developer tools

Open **Tools** and click the sliders in the relevant widget to configure it. The circular arrow runs a manual refresh.

### Project status

Click the sliders, then **Add project** to select one or more folders. They also appear on **Home**. Click **Add site**, select a project or leave **No project** selected, enter a domain and click **Add**. To use an existing site, select it next to the project under **Linked sites**.

The change count reflects uncommitted Git entries. **Ahead** counts local-only commits and **behind** counts commits only on the tracked remote branch, based on the last sync. Kromka never runs an automatic Git fetch. Hover for the branch and latest commit or choose size **L**.

Version 3.0 links sites by full folder path and migrates unique folder names automatically. The badge shows site, API or SSH availability. Without a site, a folder that matches a favourite SSH profile shows the status of its port. After upgrading from an older local build, you may need to link folders to sites again.

### Sites and PWAs

Add a domain or an HTTPS URL with a path. Omit credentials, query strings and fragments. Kromka checks the given address without following redirects. Status codes 200–399 count as available. Latency includes connection setup. On macOS 15 or later, certificate expiry appears when available. You can disable the five-minute background check.

For a progressive web app with the expected layout, enter `pwa:example.com/app/`. This enables three additional checks.

1. The page must return HTTP 200 and contain `manifest.webmanifest` and a quoted script path such as `/app/assets/main.js`.
2. The manifest must return HTTP 200 and set `start_url` to `/app/`.
3. The script must respond to a HEAD request with HTTP 200 and a JavaScript content type.

For a regular HTTPS check, leave off `pwa:`. When migrating from an older local build, Kromka skips HTTP addresses. Add the prefix explicitly for PWA checks.

### SSH and outage notifications

Use the sliders to choose favourites from the `Host` entries in `~/.ssh/config`. Kromka also supports an included `~/.ssh/config.d` directory. Select a profile to open it in Terminal. SSH handles passwords and keys.

The time beside each favourite measures a TCP connection to its configured port. The check does not log in or test services on the server. Kromka skips timing for profiles using `ProxyJump` or `ProxyCommand`. You can disable SSH checks independently of site checks.

Enable **Notify me of outages and recovery** separately in **Sites** and **SSH**. Kromka checks again 20 seconds after a failure. A second failure triggers one notification. Recovery triggers a silent banner. Both require macOS notification permission.

### Devices

**Devices** lists connected Bluetooth accessories and the battery levels macOS reports. **L** and **R** refer to the earbuds. **Case** appears when macOS reports a charge level for the case.

## Player

Use the app icons to open Helium, Spotify or Yandex Music if installed. Start playback in your preferred app. When several players are open, macOS selects the current session.

For track details and seeking, install [media-control](https://github.com/ungive/media-control) through Homebrew.

```sh
brew install media-control
```

With an active media session, Kromka uses `media-control` for playback commands. Without it, app shortcuts, basic status and system media keys still work. macOS selects the recipient of media keys. If prompted, grant Accessibility permission in macOS privacy settings. The rest of the panel works without this permission.

- **Playing** or **Video** and an accent-coloured outline indicate reported playback. A lilac outline can mean that only an audio output is open, even after pausing. Status updates depend on the player and may lag.
- While the widget is visible, Kromka reads the title, artist, position, playback rate and duration of the current macOS session. Hover over a long title to read it. Hiding the panel closes the stream. Track details are not saved in preferences.
- The progress bar needs both position and duration. If the player allows seeking, enable **Effects → Player → Click to seek** and click the bar. Kromka checks that the track is still current before sending the command.

Kromka does not inspect browser tabs or capture microphone or system audio.

## Mac usage

Click the usage widget to open Activity Monitor. It shows CPU load, an estimate of active, wired and compressed memory, and free space on the volume containing your home folder. Each displayed GB represents 1024³ bytes.

The graphs cover the last minute. New samples appear on the right roughly every two seconds. CPU uses a 0–100% scale. The memory graph adjusts to the samples with a minimum span of 1 GB. The blue segments show the fraction of disk space available. History stays in memory and resets after a long gap.

## Codex and ChatGPT

The **Codex / ChatGPT** widget is on by default. To hide it, click the clock and open **Panel**. Sign in to the installed Codex CLI with the account you want to check. Kromka briefly starts the CLI to call [account/rateLimits/read](https://developers.openai.com/codex/app-server/). It does not read conversations.

Each available window shows the percentage remaining and the local reset time. The time in the header is the last successful check. If the CLI is unavailable, the widget marks the last reading as stale and removes expired readings on refresh.

Kromka checks when you open the panel and while the widget is visible. After a successful check it normally waits five minutes. After an error or reset, it can retry after a minute. Click the circular arrow to check manually. Refreshing does not consume a reset. No new checks start while the panel is hidden.

## Appearance

Click the clock or choose **Appearance…** in the menu bar. Changes apply immediately and save automatically. Click **Done** to return to the widgets.

- **Clock** controls 12- or 24-hour time, seconds, size, digit colour and font. Choose Rounded, System, Mono, DOT, LED, Pixel, Retro Flip or Outline. Turn off digit animation in **Effects → Motion**.
- **Date** offers Full, Short, Numeric and None. Choose Classic, Accent, Calendar or DOT. Adjust the size and position the date to the left, right or below the clock. Use **Match clock colour** or choose a separate colour.
- **Panel** controls language, accent, glass density and the twelve widgets. The glass control is disabled when macOS Reduce Transparency is on. You can hide every widget and keep just the clock. Click it to reopen settings.

Each tab has its own reset button. Resetting the date keeps the clock style and vice versa. Hiding widgets or resetting appearance preserves tasks and shortcuts. Hiding the player stops metadata reads. Hiding Mac usage stops sampling.

### Themes and edge signals

**Schedule themes** lets you choose a daytime theme from 07:00 and a night theme from 20:00. **Change background by time of day** independently adjusts the tint and highlight position.

With **Highlight the screen edge** enabled, a narrow strip appears while the panel is hidden. It lights up 10 minutes before a reminder or timed deadline and goes out 5 minutes afterwards. Orange signals a failed site check, an unreachable SSH port or a certificate with seven days or less remaining.

## Effects

Click the clock and select **Effects**. Choosing a theme changes the accent. You can override it in **Panel**. Resetting effects leaves the panel accent alone.

- **Glass** controls the cursor highlight, glow, background tint from artwork, corner radius and widget spacing. Set **Glow** to zero to switch it off.
- **Motion** controls icon magnification, opening bounce, smooth resizing, task completion and digit animation. Kromka respects Reduce Motion in macOS.
- **Player** controls artwork, blur, scrolling titles, track transitions, seeking and the decorative equalizer. The animation follows playback status. Kromka scales down artwork in memory. **Open Accessibility Settings** takes you to macOS, where you can grant permission.
- **Mac** switches between charts and rings and controls colour warnings, tooltips, battery status and charging animation. Load warnings change at 80% and 93%. Disk and battery warnings use remaining capacity. The disk ring shows free space and the memory ring estimates used memory. A fully charged Mac connected to power shows no charging animation.
