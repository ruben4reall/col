<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/readme-header-dark.png">
    <img src="docs/images/readme-header.png" alt="Col: the notch, made useful" width="800">
  </picture>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-0A84FF" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-1D1D1F" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-1D1D1F" alt="Windows 10 and 11, preview">
  <img src="https://img.shields.io/badge/Linux-Wayland-1D1D1F" alt="Linux, preview">
  <img src="https://img.shields.io/badge/Swift-6-1D1D1F" alt="Swift 6">
  <img src="https://img.shields.io/badge/memory-27%20MB-1D1D1F" alt="27 MB of memory at rest on a Mac">
  <a href="https://github.com/ruben4reall/col/actions/workflows/ci.yml"><img src="https://github.com/ruben4reall/col/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

# Col

**The notch, made useful. On every Mac, and on Windows and Linux.**

[Website](https://getcol.vercel.app) · [Download for Mac](https://github.com/ruben4reall/col/releases/latest/download/Col.dmg) · [Windows and Linux](#col-on-windows-and-linux) · [Changelog](CHANGELOG.md) · [API](docs/api.md)

<p align="center">
  <img src="docs/images/readme-notch.gif" alt="Col on a MacBook with a notch: light runs around the notch, the island swells out of it with Col and four bars as its chime rings, waves spread over the desktop, then a song shows beside the camera and the island opens on its player and lyrics" width="760">
</p>

Col turns the top of your screen into a living island. While you work, it shows what matters beside the camera: the
song playing and its lyrics, your AirPods connecting, the volume, your next meeting, a build running, an AI agent
waiting for you. Hover or click, and it opens. On a Mac without a notch, such as MacBook Neo, it is an island that
floats: a small capsule in the menu bar, the way the iPhone's sits in its status bar.

Col is free and open source: a native Swift app on the Mac, with native editions for Windows and Linux. It does what
the best notch apps do, then opens the notch to your scripts, your devices and your AI agents. It was called Islet
until version 2.0.

## One island, wherever you work

Every picture here is the app itself, filmed as it runs, with a demo song and nothing of anyone's Mac or PC.

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/readme-pill.gif" alt="Col on a Mac without a notch: the pill in the menu bar plays its intro, shows a song, then opens" width="100%"><br>
      <b>A Mac without a notch</b><br>
      <sub>An island that floats in the menu bar, clear of every edge. Or Col's own notch, or a capsule below the menu bar.</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/readme-windows.gif" alt="Col on Windows: the pill at the top of the screen plays its intro, shows a song, then opens on its lyrics" width="100%"><br>
      <b>Windows 10 and 11</b><br>
      <sub>A floating pill at the top of the screen, in C# and WPF.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/readme-linux.gif" alt="Col on Linux: the pill at the top of a Wayland desktop plays its intro, shows a song, then opens on its lyrics" width="100%"><br>
      <b>Linux</b><br>
      <sub>A layer-shell overlay on KDE Plasma, COSMIC, Hyprland, Sway and niri; under XWayland on GNOME.</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/readme-drawers.gif" alt="The All drawer of the menu bar hanging from its icon like the island from the notch, its apps sorted by what they do, then going back into its icon" width="100%"><br>
      <b>A tidy menu bar</b><br>
      <sub>Drawers that drop from their icon, and your menu bar in the island.</sub>
    </td>
  </tr>
</table>

## What it does

- **Now playing.** Apple Music, Spotify, YouTube in your browser and any app that shows in Control Center, with the
  cover, a scrubber, the controls and the audio output. A cover and a live equalizer sit beside the camera while you
  work, dancing on their own or, if you choose, following the sound itself; swipe the closed island to skip a track.
- **Synced lyrics.** The words of the song beside the player, line by line, as Apple Music shows them, whatever plays:
  Spotify, Apple Music, Deezer or your browser, filling word by word when the lyrics are timed that way. Large on the
  Lock Screen and on the desktop if you like. Lyrics a little early or late, or the wrong ones, can be moved, replaced
  or hidden for one song. From LRCLIB, an open database, or your own `.lrc` files.
- **A prompter in the notch.** Your script comes out of the notch right under the camera, at the pace of your voice:
  it waits when you stop talking (Voice Pace), follows your words one by one (Voice Follow), rolls at a steady pace, or
  moves only when you move it. Recognition runs on your Mac, and the prompter stays out of screenshots, recordings and
  calls. Drive it with shortcuts, a presentation clicker or your phone. It was Souffleur, now part of Col.
- **AirPods, by model.** Col reads the model your headphones report (AirPods, AirPods Pro, AirPods Max, Beats) and
  shows each earbud and the case, or the headphones' single battery.
- **AI agents.** Claude Code, Codex, Gemini CLI, Cursor and GitHub Copilot in VS Code show in the notch while they
  work, each with its logo. When Claude Code or Codex asks for permission, the island opens with Allow and Deny and
  the whole command. Claude Code's questions come with their options, answered from the island, and its plans read as
  formatted text, with Approve and Keep Planning. A request answered in the agent's own window leaves the island at
  once. A click on a session opens its page: its title, what it does now, its folder, mode and model, the tools and
  commands it ran, the files it changed, its pull request, the agent's last message and its last steps; the arrow
  beside it brings its Terminal or iTerm2 tab, or its editor, to the front. Col never signs in to any AI service.
- **Your AI, in the island.** The AI apps of your Mac, a tap away, and your own model servers (Ollama, LM Studio,
  llama.cpp or any OpenAI-compatible server, on this Mac or another one of your network) with the model each one
  holds. Ask one a question from the island: the answer comes as it is written, and the question goes to that server
  only.
- **Volume and brightness.** A quiet gauge in the notch instead of the big square in the middle of the screen, for the
  keyboard backlight too, and Caps Lock if you like.
- **Files, clipboard, agenda.** A shelf for files with AirDrop that converts, resizes and compresses them and copies
  the text of an image, a searchable clipboard history kept in memory (only the copies you pin are saved), the next
  events of your day with a countdown before a meeting and a Join button for calls, and today's reminders.
- **A wheel on the files you drag.** Start dragging a file, tap Shift, Command or Control, and a wheel opens under the
  pointer: drop the file on a petal to convert it, to edit it (compress, crop, annotate, redact, trim, merge, sign a
  PDF) or to send it on. Pictures, PDFs, documents, spreadsheets, sound, video and archives; the original never
  changes, the result lands beside it, and everything happens on your Mac. Off until you turn it on, and every petal
  has its own switch. [How it works](docs/wheel.md).
- **One icon for the battery, the Wi-Fi and the volume.** A ring, a symbol and four dots in a single icon of the menu
  bar. Point at it and it unfolds; click it and a panel opens with a page for each of eight readings, to join a
  network, connect a device or choose the output. You choose what it shows, its colour and its size, and keep profiles.
  On macOS 27 it can take macOS's own icons out of the menu bar, and put them back. Off until you turn it on. [How it works](docs/one-icon.md).
- **Tools.** A timer that counts down in the wings, Pomodoro, the weather, a colour picker, a camera mirror, system
  stats with the graphics processor, the battery of your mouse, keyboard and trackpad, keep awake, downloads, Zen's
  downloads too with its extension.
- **Battery care.** A Battery page sets the charge limit of macOS from the island, from 80 % to 100 %, without a helper
  and without a password (macOS 26.4 or later on Apple silicon), and draws the last 24 hours of the battery. It shows
  what your Mac uses now and what the adapter gives, the apps using the most energy, and the last week: time on
  battery, charge used per hour, how long a full charge lasts, charges and lowest level. Tips come with a button: Low
  Power Mode when the battery runs low, Quit for the app using most of the energy, Dim for a very bright screen, Turn
  Off for a lit keyboard; and a word when it runs warm, the charger is too weak, apps keep the Mac awake or the battery
  wears. Settings, Battery shows its capacity, cycles, temperature and charger.
- **Col Clock and Pli.** A screen saver with the time, large and quiet on black. And, as you close the lid, your desktop
  folding on the hinge like a sheet of glass (macOS 26 or later): your wallpaper without any permission, your windows too
  with Screen Recording. It follows the lid's angle, or, on a MacBook that does not tell it, unfolds as you open the lid.
- **Privacy at a glance.** The app using your microphone or camera, right where the camera is, and a button to mute
  your Mac's microphone (⌃⌥⌘M too, if you turn it on). Col unmutes it when you turn the setting off or quit; after a
  crash, it stays muted until Col opens again.
- **Programmable.** The `colctl` command, a local API, `col://` links, Shortcuts actions and extensions put your own
  live activities and widgets in the notch. With Col Connect, your phone, Home Assistant or a build machine on your
  network push them too, each with a token of its own; and a widget can read any web address that answers JSON.
- **A tidy menu bar.** One switch tidies the icons of your menu bar into drawers, each one a single icon that drops
  its apps the way the island drops from the notch, and gives the island more room beside the notch. Smart Sort
  proposes the drawers; search finds any icon; the island's Menu Bar page holds them all.
- **A hello after each update.** Once after an install or an update, Col opens with a short intro: a line of light
  around the notch, the island swelling out of it, waves spreading over the desktop. Two and a half seconds, then
  nothing of it stays in memory; Settings, General gives it its chime, keeps it silent or turns it off.
- **Never in the way.** Each wing is only as wide as what it shows, and never covers a menu or a menu bar icon,
  measured again the moment an icon comes or goes (macOS 27's » button included). When the menu bar leaves no room
  beside the notch, the activity slips into a slim strip beneath the camera, then tucks back into the notch. The
  island steps aside in full screen and in front of the apps you pick. On a Mac without a notch, or an external
  display, it floats: a capsule in the menu bar that grows with an activity and slips below when menus need its place.
  Or choose a pill that stays inside the menu bar, Col's own notch, or a capsule below the menu bar.
- **Liquid Glass.** On macOS 26 the open island keeps a black body, so its text never sits over your windows, and the
  glass shows on its rim: Liquid (a clear pane that bends the desktop behind it), Transparent, Tinted or all Black,
  your choice, as for macOS's own glass.
- **In your language.** English, French, German, Dutch, Italian, Spanish, Brazilian Portuguese, Japanese, Korean and
  Chinese (Simplified and Traditional), following your Mac.
- **Yours to shape.** Compose each page of the open island from widgets, one across it or two side by side, add pages,
  reorder them, choose what the closed island shows first, the size (Small, the default, Compact, Standard or Large)
  and the speed. Each page keeps its icon beside the camera; once the island is open, ← and → turn the pages, ⌘1 to
  ⌘9 go to one and Esc closes it. A short welcome asks only for the
  permissions the modules you picked need.

<p align="center">
  <img src="docs/images/agent.webp" alt="A Claude Code permission request in the island: git push origin main, with Allow and Deny" width="400">
  <img src="docs/images/airpods-max.webp" alt="AirPods Max connected, with their battery" width="400">
</p>

## Install

### Download

1. [Download Col](https://github.com/ruben4reall/col/releases/latest), open the disk image and
   drag Col to Applications.
2. Open Col. It says hello from the notch, then a short welcome shows the gestures and asks for the permissions the
   modules you chose need.

Releases are signed with a Developer ID and notarized by Apple.

### Homebrew

```sh
brew install --cask ruben4reall/tap/col
```

The cask also links the `colctl` command, and `islet` for the scripts and hooks written for Islet.

Installed Islet with Homebrew? Col updates itself but keeps the name Islet.app, so Homebrew can still upgrade and
remove it. To get Col.app:

```sh
brew upgrade --cask --greedy col
```

### Updates

Col updates itself with [Sparkle](https://sparkle-project.org). The welcome asks whether to keep it up to date;
you can change your mind in Settings, General, or choose *Check for Updates…* from the island's right-click menu.
Every update is signed with Col's own key.

### Uninstall

In Settings, AI apps, disconnect your AI agents, so their settings files forget Col. From a terminal,
`colctl hooks status` shows the connected ones, and `colctl hooks uninstall --agent <name>` disconnects each of them
(`claude`, `codex`, `gemini`, `cursor` or `copilot`). Then quit Col from its right-click menu and move it to the Trash.
Its settings are in `~/Library/Preferences/ch.rubencatalao.islet.plist`. With Homebrew:
`brew uninstall --cask --zap col`.

## Col on Windows and Linux

Col 3 brings the island to Windows and Linux as a **preview**: native apps, not a web view, built for each system and
sharing Col's API, its `colctl` command and its agents' hooks.

| | Windows 10 and 11 | Linux |
|---|---|---|
| Made with | C# and WPF | Vala, GTK 4 and libadwaita |
| The island | A floating pill at the top of the screen | A floating pill, a layer-shell overlay on KDE Plasma, COSMIC, Hyprland, Sway, niri; under XWayland on GNOME |
| In it | The intro and its chime, now playing (system media controls) with synced lyrics, Claude Code and Codex with Allow and Deny, the volume, the battery, a timer, clipboard history, keep awake | The intro and its chime, now playing (MPRIS) with synced lyrics, Claude Code and Codex with Allow and Deny, the volume (PipeWire or PulseAudio), the battery (UPower), a timer, clipboard history, keep awake |
| Install | [Installer](https://github.com/ruben4reall/col/releases/latest/download/Col-windows-setup.exe), or a zip for [x64](https://github.com/ruben4reall/col/releases/latest/download/Col-windows-x64.zip) and [Arm64](https://github.com/ruben4reall/col/releases/latest/download/Col-windows-arm64.zip) | `.deb` for Ubuntu 24.04+ and Debian 13 ([amd64](https://github.com/ruben4reall/col/releases/latest/download/col_amd64.deb), [arm64](https://github.com/ruben4reall/col/releases/latest/download/col_arm64.deb)), a tarball ([x86_64](https://github.com/ruben4reall/col/releases/latest/download/Col-linux-x86_64.tar.gz), [aarch64](https://github.com/ruben4reall/col/releases/latest/download/Col-linux-aarch64.tar.gz)), an Arch PKGBUILD |
| Details | [windows/README.md](windows/README.md) | [linux/README.md](linux/README.md) |

The Windows builds are not signed yet: SmartScreen asks once, choose More info, then Run anyway. The pages you compose,
the prompter, the shelf, the agenda and the AI page stay on the Mac for now.

## Connect your AI agents

In Settings, AI apps, click Connect next to each agent, or from a terminal:

```sh
colctl hooks install --agent all      # every agent found on this Mac
colctl hooks status
```

| Agent | Where Col adds its hooks | In the notch |
|---|---|---|
| Claude Code | `~/.claude/settings.json` | Sessions, and permission requests with Allow and Deny |
| Codex | `~/.codex/hooks.json` | Sessions, and permission requests with Allow and Deny |
| Gemini CLI | `~/.gemini/settings.json` | Sessions, and a sign when Gemini waits for you |
| Cursor | `~/.cursor/hooks.json` | Agent sessions, their edits and commands |
| GitHub Copilot in VS Code (Local harness) | `~/.copilot/hooks/col.json` | Sessions, prompts and tools; VS Code handles permissions |

Col keeps a backup of every file it edits and leaves the rest untouched. Codex runs a new hook once you trust it with
`/hooks`. Copilot hooks are observational: VS Code applies each session's own permission mode, including bypass,
without Col forcing an extra approval. This uses VS Code's Local agent harness; the Agent Host harness has a separate hook format.
If Col is closed, hooks exit at once. Other agents or scripts can do the same, for example:
`colctl agent Aider working --message "Refactoring"`.

## Programmable notch

```sh
colctl push build --title "Build" --symbol hammer.fill --tint orange --progress 40%
colctl done build
```

The command, the local API over a Unix socket that only your account can open, `col://` links and extensions are
described in [docs/api.md](docs/api.md) and [docs/extensions.md](docs/extensions.md). Widgets have
[their own format](docs/widgets.md), and [Col Connect](docs/connect.md) opens the same routes to your phone (a
Shortcut), Home Assistant or any device of your network. [Col for Zen](docs/browser.md) brings the browser's downloads
into the island, with their name and progress.

```sh
colctl widget set temp --title "Living room" --value 21.5 --unit °C --symbol thermometer.medium --tint orange
```

## A tidy menu bar

Beside the notch there is room for about a dozen icons, and the rest vanish behind it. Turn on Settings, Menu Bar,
Tidy the menu bar into drawers, and Col sorts them for you.

<p align="center">
  <img src="docs/images/drawers.webp" alt="The All drawer of the menu bar dropped from its icon: icons sorted into Files and Cloud, Security and VPN, Messages, AI, Developer and Other" width="552">
</p>

- **Drawers.** Each drawer is one icon in the menu bar. A click drops it right out of that icon, black like the
  island, and a click on an app opens that app's own menu, as if its icon had been there all along. The clock,
  Control Center, the battery, Wi-Fi and Sound stay in view.
- **In the island.** The open island's Menu Bar page holds every drawer, a tap away from any icon's menu. Turning the
  drawers on adds the page.
- **A drawer in one gesture.** In Settings, Menu Bar, Arrange, drop one icon on another and both share a new drawer,
  named after them, like a folder on the iPhone.
- **Smart Sort.** Col reads what each app is for and proposes drawers: Files and Cloud, Security and VPN, Messages,
  AI, Developer and more. You see the result before it applies, and new icons find their drawer by themselves.
- **Search and Focus.** ⌃⌥⌘Space and two letters open any icon's menu, wherever it lives. ⌃⌥⌘F leaves only the clock
  and Control Center, for a presentation or a screen share.
- **More room for the island.** Fewer icons beside the notch, wider wings.
- **Make it yours.** Drawers' icons and names, a tint for the menu bar, profiles, and triggers that change the menu
  bar while an app is open, on battery or with an external display.
- **Nothing lost.** Turn it off, quit Col, or let it crash, and every icon is back in the menu bar.

It needs macOS 26 or later and the same permission as the wings: Device Control and Data Access, Accessibility before
macOS 27. On macOS 26, Col arranges icons with Command-drags, as you would; on macOS 27 it asks macOS to hide whole
apps, and Col must run from the Applications folder. Off, nothing of it runs. The drawers come from
[Tiroir](https://github.com/ruben4reall/tiroir), by the same author: if Tiroir runs, Col leaves the menu bar to it
and offers to quit it, and the first time, Tiroir's drawers, profiles and look come along.

## Permissions

Each one only if a module you chose needs it:

- **Device Control and Data Access** (Accessibility before macOS 27), to take over the volume and brightness keys and
  to measure the menu bar, so the island never covers it, and, if you turn them on, for the drawers to see which app
  owns each icon and open it. Without it, activities show beneath the camera and every icon stays in the menu bar.
- **Calendars and Reminders**, for the agenda.
- **Bluetooth**, for the battery and the model of your headphones, and for the one icon's list of devices.
- **Camera**, only while the mirror is open.
- **Microphone**, for the prompter's voice modes, only while a take runs. The sound is analysed on your Mac and never
  recorded.
- **Speech Recognition**, for the prompter's Voice Follow, on your Mac only.
- **Local Network**, for the prompter's phone remote, Col Connect and the AI servers you add on another machine.
- **Location**, only for the weather where you are, if you turn the weather on without typing a city, and for the names
  of the Wi-Fi networks in the one icon's panel: macOS gives them only to apps allowed to use your location.
- **Automation of Terminal and iTerm2**, the first time you click an agent's session, to bring its tab forward.
- **Downloads folder**, only if you turn on Downloads in progress, to show the files your browser is still writing.
- **System Audio Recording**, only if you turn on Bars that follow the sound, so the bars move with the music. The
  sound is analysed on your Mac as it plays and never recorded or sent.

## Privacy

- No account, no telemetry, no analytics, no crash reports.
- Col uses the network for these, and nothing else:
  - The update check, once a day, which you can turn off in Settings, General. Sparkle's system profile is off.
  - [LRCLIB](https://lrclib.net), an open lyrics database, while lyrics are on (Settings, Music and lyrics). Only the
    title, artist, album and length of the song that plays are sent; when you look for other lyrics for a song, its
    title and artist again. Lyrics are on in a new install, where the welcome shows the choice; after an update from
    Islet they stay off until you turn them on.
  - The AI servers you add yourself, and the Ollama or LM Studio installed on this Mac, which Col asks on this Mac
    only (localhost). Your questions go only to the server you picked.
  - The prompter's phone remote, which listens on your local network only while you turn it on.
  - [Open-Meteo](https://open-meteo.com), for the weather, once you turn it on (Settings, Weather and tools). Only a
    position rounded to about a kilometre is sent, at most every 30 minutes and only while the weather shows.
  - The sound and video tools of the file wheel (FFmpeg, 11.5 MB), once, from Col's GitHub page, the first time a petal
    needs them and only if you have not installed FFmpeg yourself. Col checks the file before it uses it.
  - Col Connect, off until you turn it on: it listens on your local network and answers only the devices you paired.
  - The web addresses you give widgets, read only while the widget shows, and a widget's button when you press it.
- The clipboard history lives in memory and skips copies that password managers mark as private. Only the copies you
  pin are saved, in Col's settings.
- Scripts and agents reach Col through a socket in your user folder, mode 0600, which never listens on the network.

[SECURITY.md](SECURITY.md) lists everything Col touches on your Mac.

## Light on your Mac

| | Col | Notch app A | Notch app B | Notch app C |
|---|---|---|---|---|
| Memory at rest | **27 MB** | 56 MB | 71 MB | 106 MB |
| Processor at rest | **< 0.01 %** | 0.01 % | 3.9 % | 6.8 % |

One minute idle after launch, helper processes included, on a 14-inch MacBook Pro (M3 Pro): Col 3.0 on macOS 27.2, the
other apps on macOS 26.5. Col 3 does much more than Col 2 (15 MB), and still sleeps at rest. While you use
the Mac, clipboard history checks the pasteboard every two seconds and Col uses about 0.013 %. How it is measured:
[docs/benchmark.md](docs/benchmark.md).

The island is a borderless window exactly the size of the notch; its outline is a Core Animation shape morphed with
springs, and the wings are animations the system plays by itself. The pages are SwiftUI views created as the island
opens and thrown away as it closes, and the Liquid Glass under them only draws while the island is open.

## Compatible Macs

- macOS 14 Sonoma or later, Apple silicon and Intel, up to macOS 27.
- **In the notch** on MacBook Pro 14 and 16 inch (2021 and later) and MacBook Air 13 and 15 inch (M2 and later).
- **Floating** on every other Mac, MacBook Neo included, and on external displays; or a pill that stays inside the menu
  bar, Col's own notch, or a capsule below the menu bar (Settings, Appearance, Shape).
- **Around the camera** on the MacBook Pro with a touch display and Apple's own Dynamic Island (OLED, November 2026):
  Col becomes a capsule that leaves Apple's island its room, and answers to a finger. Built from the measurements
  published for that Mac, not tried on one yet. Below the menu bar (Settings, Appearance, Shape) stays available.
- Without Device Control and Data Access (Accessibility before macOS 27), Col cannot see the menu bar, so activities
  show beneath the camera rather than over what it cannot see.

## Private macOS APIs

Col uses private macOS functions for ten features. Each is looked up at runtime: if a macOS update removes one, its
feature turns off and nothing crashes.

| Feature | Functions | Why |
|---|---|---|
| Now playing | `MRMediaRemoteGetNowPlayingInfo`, `MRMediaRemoteSendCommand` and neighbours (MediaRemote) | Since macOS 15.4 only Apple-signed processes may read them: Col's helper runs inside `/usr/bin/perl`. Approach from [ungive/mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (BSD 3-Clause), rewritten. |
| Brightness | `DisplayServicesGetBrightness`, `DisplayServicesSetBrightness` | Reading and setting the built-in display's brightness. |
| Keyboard backlight | `KeyboardBrightnessClient` (CoreBrightness): `brightnessForKeyboard:`, `setBrightness:forKeyboard:` | Reading and setting the backlight when its keys are pressed, so the island shows its level. |
| Headphone battery and model | `batteryPercentLeft`, `batteryPercentCase`, `productID` on `IOBluetoothDevice` | AirPods report them through properties IOBluetooth does not document. |
| Liquid glass of the open island | The `glassBackground` filter of `NSGlassEffectView` (Core Animation): its refraction and blur inputs | Liquid Glass can bend what lies behind it like a lens, but macOS turns that off on large panels and frosts them. Only inputs that exist are set: otherwise the glass stays Apple's own. |
| Transparent glass of the open island | `CABackdropLayer`, `CAFilter` (Core Animation) | A light blur of the desktop with a set strength: Liquid Glass has no setting clear enough to see through a panel this size. Without them, Transparent uses Liquid Glass. |
| Lock Screen and its lyrics (beta, off by default) | `SLSMainConnectionID`, `SLSSpaceCreate`, `SLSSpaceSetAbsoluteLevel`, `SLSShowSpaces`, `SLSSpaceAddWindowsAndRemoveFromSpaces` (SkyLight) | Only a window in a space at lock screen level can draw above it. Technique from [Lakr233/SkyLightWindow](https://github.com/Lakr233/SkyLightWindow) (MIT), rewritten. |
| Bars that follow the sound (off by default) | `TCCAccessPreflight`, `TCCAccessRequest` (TCC) | macOS has no public way to tell whether System Audio Recording was allowed, nor to ask before recording starts. Without them, macOS asks the first time the bars listen. The sound itself comes from Core Audio's public process taps. |
| Menu bar drawers on macOS 27 (off by default) | `MBAssessmentModeConfiguration`, `MBAssessmentModeAssertion` (MenuBarClientCore) | macOS 27 draws the whole menu bar in one agent; this restriction is the only way another app can leave icons out. Loaded only once the drawers start. Technique from [MenuBarHider](https://github.com/happy666End/MenuBarHider) (MIT) and [Ellipsis](https://github.com/ronny/ellipsis) (Apache-2.0), rewritten. |
| Menu bar drawers on macOS 26 (off by default) | `SLSSetConnectionProperty` with `SetsCursorInBackground` (SkyLight) | Hides the pointer while the drawers move icons with Command-drags, so it does not blink. Without it, it blinks. |

## Build from source

You need Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
git clone https://github.com/ruben4reall/col.git
cd col
swift test --package-path Packages/ColKit   # the island's rules, activities, agents, parsers
swift test --build-system native --package-path Packages/TiroirKit # the drawers, both engines on a simulated menu bar
scripts/build.sh                               # prints the path of the Debug app
open .build/xcode/Build/Products/Debug/Col.app
```

- A clone kept in a synced folder (iCloud Drive) can make codesign refuse the build: set `COL_BUILD_DIR` to a
  folder outside it, for example `COL_BUILD_DIR=~/Library/Caches/Col/Xcode scripts/build.sh`.

- `swift scripts/fake-player.swift` publishes a silent track, to work on the player without sound.
- Debug switches, for screenshots and for working on one screen: `-ColOpen YES`, `-ColPage live`,
  `-ColDemo headphones` or `max`, `-ColSettings island`, `-ColIntro YES` or `NO`, and `-ColFilm YES` for the README's
  film. A development build never opens at login: the Col in Applications keeps that. `scripts/capture-site.sh` uses them to photograph the
  real app for the website and this README. With the menu bar option on, `-ColDrawersDemo YES` shows generic icons
  and never touches your menu bar or your drawers, and `-ColDrawersPane layout`, `-ColDrawersWelcomeStep 2`,
  `-ColDrawersOpen 0` (or `all`) and `-ColDrawersSearch cl` open one of the drawers' screens. `-ColDrawersBackdrop`
  lays a picture under the drawers and draws their own icons on its menu bar, since a capture of Col's windows has
  no menu bar; `COL_CONFIGURATION=Release scripts/capture-site.sh` films the app as people get it.
- `node site/tools/audit.mjs` checks the website at four sizes under its production headers (errors, blocked
  resources, broken images, overflow, the contrast of every text) and writes a screenshot of every section to
  `site/.shots/`; `node site/tools/visit.mjs` tries the sixteen features of its demonstration Mac with a real mouse and
  keyboard, and checks that each one answers.
- The website opens on a Mac that works: `site/js/try/` redraws the app's pages in the browser, with the app's own
  numbers (the wheel's geometry, the folding desktop's shader, the formats and the tools). The captures of the real
  app come from `-ColDemoShelf <folder>`, `-ColDemo clipboard` and `brand/scripts/demo-files.swift`: the user's own
  shelf and clipboard are never read.
- `scripts/make-intro-sound.sh` writes the intro's chime from code (`scripts/make-intro-sound.swift`), for the three
  systems, and `scripts/make-readme-gifs.sh` turns the films of the real app into this README's pictures.
- `scripts/release.sh` makes a disk image. Without `COL_TEAM_ID` it is ad hoc, for your own use; with a team it is
  signed, notarized and stapled, and `scripts/finish-release.sh` writes the signed update feed.

| Folder | What lives there |
|---|---|
| `Packages/ColKit/Sources/ColCore` | Geometry, the rules that open and close the island, activities, agents, parsers. No AppKit, fully tested |
| `Packages/ColKit/Sources/ColShell` | The panel, Core Animation drawing, SwiftUI pages, system monitors, the socket server |
| `Packages/TiroirKit` | The menu bar's drawers, from Tiroir: Smart Sort, the macOS 26 and 27 engines, their windows. Private functions in `TiroirSystem/PrivateAPI.swift` only |
| `Packages/WheelKit` | The file wheel: `WheelUI` (the gesture, the wheel and its motion) and `WheelEngine` (the conversions, tools and editors behind the petals) |
| `App/` | Entry point, updates, Shortcuts actions |
| `MediaBridge/` | The helper that reads now playing information |
| `CLI/` | The `colctl` command and the agents' hooks |
| `site/` | The website and the update feed |

## Credits

- Now playing on macOS 15.4 and later: the technique of [ungive/mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (BSD 3-Clause), rewritten.
- The window above the Lock Screen: the technique of [Lakr233/SkyLightWindow](https://github.com/Lakr233/SkyLightWindow) (MIT), rewritten.
- The menu bar's drawers come from [Tiroir](https://github.com/ruben4reall/tiroir) (MIT), by the same author. Hiding
  icons on macOS 27: the technique of [MenuBarHider](https://github.com/happy666End/MenuBarHider) (MIT) and
  [Ellipsis](https://github.com/ronny/ellipsis) (Apache-2.0), rewritten. The divider on macOS 26: the technique of
  [Hidden Bar](https://github.com/dwarvesf/hidden) (MIT), rewritten.
- The work behind the file wheel's petals comes from [YummyOrange](https://github.com/furqan4545/yummyorange) (MIT), by
  Furqan Ali. Sound and video by [FFmpeg](https://ffmpeg.org) (LGPL), a separate program.
- Updates by [Sparkle](https://sparkle-project.org) (MIT).
- The logos of AI apps and agents whose app is not installed: [LobeHub Icons](https://github.com/lobehub/lobe-icons) (MIT). The logos belong to their owners.

Licenses and notices: [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

## Contributing

Bugs and ideas go to [issues](https://github.com/ruben4reall/col/issues); pull requests are welcome. Thanks to
[@BonnetAdam](https://github.com/BonnetAdam), who brought GitHub Copilot in VS Code to the notch.
[CONTRIBUTING.md](CONTRIBUTING.md) gives the workflow and the promises every change keeps (light, native, the rules
tested in `ColCore`), and [SECURITY.md](SECURITY.md) how to report a vulnerability privately.

Col follows the language of your Mac, in eleven languages: English, French, German, Dutch, Italian, Spanish, Brazilian
Portuguese, Japanese, Korean, Simplified and Traditional Chinese. Its translations were made by AI, not by native
speakers: if a word sounds wrong in your language, please [fix it](CONTRIBUTING.md#translations).

## License

MIT. See [LICENSE](LICENSE).

Col is not affiliated with Apple. MacBook, AirPods and macOS are trademarks of Apple Inc.
