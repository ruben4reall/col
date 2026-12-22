# Changelog

Each release's section is what Col's update window and the GitHub release show. Dates are in ISO format.

## Unreleased

- **An island that floats, for Macs without a notch**, such as MacBook Neo, and for external displays. At rest it is a
  small capsule in the menu bar. With music, a timer or an agent it grows and comes forward, its cover and figures large
  enough to read on a small screen, and it opens into a card clear of every edge, its pages in one row. When an app's
  menus need its place, it slips right below them and leaves a slim handle to open it from. If you had already chosen
  how the island looks there, nothing changes: Settings, Appearance, On screens without a notch.
- **Lighter over a day**: on macOS 27, Col's memory grew by a little every minute it ran, because of how
  it listened to the menu bar, and shutting the lid once left two hidden windows the size of the screen in memory. After
  a day of use Col could weigh over 100 MB. Both are gone.
- **Less work while you move the pointer**: with icons tucked away in drawers, Col followed every move of the pointer to
  know when it reached the clock. It now looks only as often as the distance to the clock calls for, and not at all once
  the pointer rests.
- **At ease on a Mac with 8 GB**: Col keeps fewer full-size copied images there, and when macOS runs short of memory it
  lets go of what it can make again.
- **Clearing the clipboard history** also forgets the full-size images it kept.
- For developers: running the tests no longer takes the socket away from the Col that is installed and running.

## 3.6.0 (2026-12-21)

- **Every agent session has its own page**: click a session in the island and see all of it: its title, what it does
  now in full, its requests, its folder, mode and model, the tools and commands it ran, the files it changed, the lines
  added and removed, its pull request, the agent's last message and its last steps. The arrow beside it still brings
  its window to the front.
- **A request answered in the agent's window leaves the island at once**: when you answered Claude Code in its own
  window, the card could stay in the island until the next step. Col now notices that the agent no longer waits and
  takes the card away. The notice that an agent waits at its prompt after an answer no longer shows as a request, and a
  session quiet for half an hour leaves the list.
- **The battery tells more, and what to do about it**: what your Mac uses now and what the adapter gives, the apps
  using the most energy, and the last week: time on battery, charge used per hour, how long a full charge lasts,
  charges and lowest level. Tips come with a button: Low Power Mode when the battery runs low, Quit for the app using
  most of the energy, Dim for a very bright screen, Turn Off for a lit keyboard; and a word when apps keep the Mac
  awake, when the battery often runs nearly empty, or when it wears. All of it is read only while a battery page shows.
- **The one icon, quicker**: it unfolds sooner and faster, keeps its pace when the Mac is busy, follows the screen's
  own refresh rate, and starts its readers once it stands still. Its panel opens, turns pages and resizes faster.
- **The battery card on the Small island** shows its figures alone when its title does not fit.

## 3.5.0 (2026-12-13)

- **The island says when a new version is ready**: a card names it, with a button that installs it and one for later. It
  waits for a moment when you are at your Mac and nothing else is on the island, and mentions the same version at most
  every three days. Until now the update window could open behind your other windows, unseen.
- **What you ask a model stays with its server**: a server that answered with a redirect could send the question, and the
  token that opens it, on to another address. Col now refuses to follow.
- **At home on the MacBook Pro with a touch display**: its camera sits in a hole of the screen instead of a notch. The
  island now takes the shape of a capsule on the camera's line, all but invisible at rest, with its activities on each
  side of the camera, and opens around it. A finger opens it, a tap elsewhere closes it, and the menu bar's drawers and
  panels answer to touch as well. Built from the measurements published for that Mac, not yet tried on one.
- **The fold of the desktop on every MacBook**: it followed the lid's angle, which some MacBooks do not tell. On those,
  the desktop now waits folded while the lid is shut and unfolds as you open it. The settings say which of the two your
  Mac does. Rehearsed by hiding the sensor of a recent MacBook, not yet tried on one that has none.
- **A live stream with no end** no longer upsets the music: a player that gives an infinite length stopped the part of
  Col that reads what plays, and a length beyond reason could take the app down.
- **A damaged document no longer takes Col down**: converting a file with impossible numbers in it (letters of any size, a
  picture with more pixels than memory, a sheet repeated without end) could stop the app or keep it busy for ever. Such
  a file now converts as well as it can, or is refused. Tried on three thousand files damaged on purpose.
- **Lighter at rest**: with Pli on, Col reads the lid's angle only as often as it can matter and lets macOS group
  those readings, so it wakes the processor far less; and once the fold is over it gives back every picture it drew.

## 3.4.0 (2026-12-13)

- **A wheel on the files you drag** (off until you turn it on, in Settings, File wheel): start dragging a file in the
  Finder or any app, tap a key, and a wheel of petals opens under the pointer. Shift converts (pictures, PDFs,
  documents, spreadsheets, presentations, books, sound, video, archives), Command opens the tools (compress, crop,
  resize, adjust, annotate, redact, add a background, edit and sign a PDF, organize its pages, protect it, trim, split,
  merge, mute, change the speed, take a frame…), Control sends the file on (AirDrop, copy, move, the shelf, or a small
  picture that floats above your windows). The original never changes: the result lands beside it, and the island shows
  it for a moment, ready to be dragged on or undone. Everything happens on your Mac, without any permission.
- **Yours to shape**: each wheel and each petal has its own switch, with the three keys, the look (frosted glass or
  black, like the island), the sounds, the taps under the finger, and whether the island opens on the result.
- **Sound and video** use the FFmpeg you installed, or Col's own build, fetched once and checked before it is used.
- **One icon for your battery, Wi-Fi and volume** (off until you turn it on, in Settings, One icon): a ring, a symbol
  and four dots in a single icon of the menu bar. Point at it and it unfolds into one icon per reading; click it and a
  panel opens, with a page for each: battery, Wi-Fi, Bluetooth, volume, network activity, memory, processor, disk. Join
  a network, connect a device, choose the output, set the charge limit, all from there.
- **Made your way**: what goes in the ring, the centre and the dots, ten colours, three sizes, what unfolds and what
  the panel lists, and profiles to switch to with a right-click. Col reads only what shows.
- **Room in the menu bar**: on macOS 27 a switch takes macOS's own battery, Wi-Fi, sound and Bluetooth icons out while
  the one icon shows them, and puts them back as they were when you turn it off or quit Col.
- **Pli folds without any permission**: until now, without Screen Recording, closing the lid only brought a blur too
  faint to see. Your wallpaper now folds on the hinge, following the lid's angle; allow Screen Recording and your
  windows fold with it.
- **Pli's settings, in Col's**: the glass, the lid, the shortcuts and a MacBook to try them on are all in Settings, Pli,
  in Col's ten languages, with a button that plays the fold on your screen. No second window any more.
- **What's new in Col 3.4**: the card the island shows once after an update presents the wheel and the one icon, each
  with the button that turns it on.
- **Nothing cut short, again**: the Battery page's day card says "24h" when "Last 24 hours" does not fit. In the Small
  island the Pomodoro's phase stays on one line ("Concentration" in French), and a model server on the AI page shows
  its model's name, or its own name alone, instead of "qw…4 GB".
- **VoiceOver**: Pli's settings say durations in full, "45 milliseconds" rather than "45 ms".
- **The drawers' icon stays in sight on macOS 27**: it comes up beside Control Centre as it should, instead of at the far
  left of the icons, where a full menu bar hides it. Its right-click menu no longer loses its first line.

## 3.3.1 (2026-12-10)

- **Fixed**: activities could stay beneath the camera for good when Col read the menu bar once too early, just after
  an update or at login, or while a busy app answered late. Col now reads it again a second later, then every few
  seconds until it can, and they come back beside the camera on their own.
- **Glass, reworked**: under Liquid, Transparent or Tinted glass the open island's body now stays black, and the glass
  shows only on a rim along its sides and lower edge. Text and controls never sit over the windows behind any more.
- **Written your way**: the System page writes memory, disk space and network rates with the units and the decimal mark
  of the Mac's region (9.5 Go, 340 ko/s in French).
- **Nothing cut short**: in the Small island the Timer and Pomodoro switch and the prompter's Scripts button show
  their symbols when their names do not fit, and say their names on hover. The battery ring keeps its figure clear of
  the charge limit's mark.
- **Quieter by default**: the title of each new song, the intro's chime and the large headphones card are off unless
  you turn them on in Settings (headphones still show in the closed island). The intro plays once after an install or an
  update, not at every login. The peek under the pointer settles with less bounce.
- **A calmer Home page**: without the calendar, one quiet line offers it beside the clock instead of a card.
- **Find your way**: every page keeps its icon beside the camera, even in the Small island. Tabs that do not fit on the
  left continue on the right, before Settings, instead of turning into dots; the tabs and Settings are larger and share
  one size. The battery is now the Battery page's own icon, at the size of the others, its level on hover. The Tools
  page's colour picker, mirror and keep-awake share one face, a round icon and its name, lined up. The Shelf shows its
  dashed outline only while files hover over it, and the Clipboard's empty page says it in one line.
- **Keys**: once the island is open with the shortcut or a click, ← and → turn the pages, ⌘1 to ⌘9 go to one, Esc
  closes it and ⌘, opens Settings (Settings, Shortcuts and Gestures).
- **Finished to the detail**: the timer's durations no longer touch their capsule's ends. The System page's five cards
  share one grid, names, figures and bars on the same lines, with "11 GB of 18 GB" for memory. The Battery page shows
  its figure beside the ring instead of squeezed inside, and the charge limit is one segmented control, large enough
  to hit without aiming.
- **Settings, simpler**: in General, the intro is one choice (with its chime, without sound, never), below where the
  island shows. In Live Activities, what shows comes first and the order when several run comes last.
- **Lighter on the processor**: the System page, the timer and the Pomodoro no longer roll their digits and sweep
  their ring every second. Each roll blurred every digit on the processor: with the System page open, Col used about
  twenty times less processor time in our measurement, and half the memory. The disk's free space is read every
  thirty seconds, away from the island's own work, instead of every second.
- **A drawer of two icons in one gesture**: in the drawers' Layout settings, drop one icon on another and both go
  into a new drawer named after them ("Postern and Bridge"), like a folder on the iPhone; dropped on an icon already
  in a drawer, it joins that drawer.
- **Colours that mean something**: beside the camera, a coming call shows two people in its calendar's colour instead
  of a camera, which stays for a camera really on (green, as macOS shows it).

## 3.3.0 (2026-12-09)

- **Battery care**: a Battery page in the open island and a Battery pane in Settings. Set the charge limit of macOS
  from the island, from 80 % to 100 %, without a helper and without a password: Col uses the limit the system itself
  offers on Apple silicon, so it keeps working through sleep, restarts and updates, and it stays in step with System
  Settings. Charge to Full Now lifts it once, for a day away from the desk. The page draws the last 24 hours of the
  battery, what it used and what it took back, and says when the limit is reached; the pane shows the battery's
  capacity, cycles, temperature and charger. When the Mac spends most of its days plugged in, when the battery runs
  warm, or when the charger is too weak to keep up, Col says so. The history stays on this Mac, a week of it. The
  charge limit needs macOS 26.4 or later on a Mac with Apple silicon.
- **A smaller island**: a new Small size, now the default, opens the island close to the notch, a light card rather
  than a panel: it shows the same pages as Compact, drawn a little smaller, so every widget keeps its room. Compact,
  Standard and Large stay in Settings, Appearance, and a size you chose before is kept. Under the pointer the island
  now swells less and with a little more bounce, a nudge rather than a step towards opening.
- **Col Clock, a screen saver**: the time, large and quiet on black, with the date above it the way the lock screen
  sets it, in the Mac's own language and 12 or 24 hour style. The minute changes with a slow fade, and the clock moves
  a few points every minute so the screen never keeps it. Install it from Settings, General, then pick it where you
  choose your screen saver; Col keeps it up to date with each new version.
- **Pli, inside Col**: as you close the lid, your desktop turns to a sheet of glass that folds on the hinge, following
  the lid's real angle. Turn it on in Settings, Pli (macOS 26 or later); Pli's own settings, for the look of the glass,
  its motion and its shortcuts, open from there. The Pli app stays available on its own: while it is open, Col leaves
  the fold to it. Nothing of Pli runs while the option is off.
- **Col for Zen**: an extension for Zen shows the browser's downloads in the island, with the file's name, its
  progress and the time left, then a check mark. Settings, Live Activities, Browser, Connect Zen. Downloads of private
  windows are never reported, and the extension reaches nothing of Col but its own downloads (docs/browser.md).
- **Windows and Linux**: no change since 3.2.0; this version's news are for the Mac.

## 3.2.0 (2026-11-25)

- **An intro when Col opens**: as it starts, at login or after an update, a line of light runs around the notch, the
  island swells out of it with Col in one wing and four bars in the other, and a short chime rises, each of its bells
  sending a wave out over the desktop; then the island tucks back in. The whole intro is handed to the system at once,
  so the picture keeps time with the sound however busy the Mac is as Col starts, and nothing of it stays in memory
  afterwards. Turn it off, or keep it without its chime, in Settings, General, where it can also be seen again. It
  never plays over a full screen app or with the screen locked, and with Reduce Motion the island only fades in and
  out. The chime is Col's own, written in code, with no sample from anywhere. On Windows and Linux too.
- **Drawers, redrawn**: a drawer now drops from its icon the way the island drops from the notch, a black drop whose
  neck lights the drawer's own icon, its apps arriving one after the other. The All drawer shows every drawer under its
  name, its icons in rows instead of a scrolling line.
- **Your menu bar in the island**: a Menu Bar page in the open island holds your drawers, one tap away from any icon's
  menu, and turning the drawers on adds it. Until they are on, the page offers to turn them on; so does the card that
  introduces this version.
- **Fixed**: a development build of Col could take over opening at login from the Col in Applications, which then
  stopped opening at login and receiving updates. Development builds now leave the login item alone, and the installed
  Col takes it back as it opens in this version.
- **Fixed**: on macOS 27 the menu bar's tint, one of the drawers' options, was drawn below the menu bar, over the top
  of your windows; it lies on the menu bar again.
- **Fixed**: the drawers' tests no longer compile for the wrong system with Xcode 27, and a release now refuses to
  start when Windows or Linux do not carry the Mac's version.

## 3.1.0 (2026-11-17)

- **A tidy menu bar**: one switch in Settings, Menu Bar, tidies the icons of your menu bar into drawers, each one a
  single icon, and gives the island more room beside the notch. Smart Sort proposes the drawers the first time; a
  click on a drawer opens it right under it, ⌃⌥⌘Space finds any icon, and ⌃⌥⌘F leaves only the clock and Control
  Center. Drawers' icons, a tint for the menu bar, profiles and triggers are in the drawers' own settings. These are
  the drawers of Tiroir, now part of Col: off by default, nothing of them runs until you turn them on, they ask for no
  permission of their own, and if Tiroir is open, Col leaves the menu bar to it and offers to quit it. The first time,
  Tiroir's drawers, profiles and look come along. Turn the switch off, quit Col or let it crash, and every icon comes
  back. macOS 26 and later; on macOS 27, Col must run from the Applications folder.
- **A smaller island**: each wing is now only as wide as what it shows, so an icon keeps an icon's width beside a
  line of text, and the default reach beside the camera is narrower (Narrow, Standard and Wide are now 64, 100 and
  140 points). Icons and spacing in the wings are a little tighter too.
- **Beneath the camera**: when the menu bar leaves no room beside the notch, as with an app whose menus run past it,
  or when Col cannot read the menu bar yet, an activity now shows in a slim strip beneath the camera instead of over
  menus and icons. Music, timers and other running activities show there for a few seconds, then tuck into the notch
  so the top of your window stays free; what needs you stays until you answer. Settings, Appearance can keep
  activities beneath the camera all the time.
- **The microphone says who, then steps aside**: when an app starts listening or filming, the island says which one
  for a few seconds, then leaves it to macOS's own indicator in the menu bar. Dictation that starts and stops is
  announced once. Settings, Live Activities can keep it in the island while in use, and a muted microphone still
  stays in sight.
- **Fixed**: Col read the menus of the frontmost app even when an alert agent without menus came to the front, and
  could then spread its wings over another app's menus. It now reads the app that owns the menu bar, measures again
  whenever that app changes or Accessibility is granted, and treats a menu bar it cannot read as full. On macOS 27.2
  it also counts every app's icon beside the notch, where it used to see only Apple's own.

## 3.0.0 (2026-11-16)

- **Col on Windows and Linux**: the island comes to Windows 10 and 11 and to Linux as a preview, as native apps
  built for each system (C# and WPF on Windows; Vala, GTK 4 and libadwaita on Linux), not a web view. A floating pill
  at the top of the screen shows what plays with its synced lyrics, your volume and battery, a timer, your clipboard,
  and Claude Code and Codex with Allow and Deny, through the same `colctl` command, API and hooks as on the Mac. On
  Linux it is a layer-shell overlay on KDE Plasma, COSMIC, Hyprland, Sway and niri, and runs under XWayland on GNOME.
  Download the Windows installer or zips, or the Linux `.deb` packages and tarballs, from the release. The Windows
  builds are not signed yet: SmartScreen asks once.
- **Eleven languages**: Col now speaks German, Dutch, Italian, Spanish, Brazilian Portuguese, Japanese, Korean, and
  Simplified and Traditional Chinese, besides English and French, and follows the language of your Mac (or the one you
  pick in Settings, General). The translations were made by AI: if a word sounds wrong, you can fix it.
- **What's new, in the island**: once after the update, the island opens on what Col 3 brings, tile after tile.
- **Since 2.0**, in short (each version has its own notes below): the wings are made for macOS 27 and never cover
  the » button, a menu or an icon; screens without a notch get a pill in the menu bar (2.1). Lyrics on the Lock Screen
  and on the desktop, word by word, and bars that follow the real sound (2.2). Weather, your next meeting, a
  microphone mute, your accessories' batteries, Pomodoro and tools for the shelf (2.3). Col Connect for your phone and
  your home, widgets from anywhere, and Claude Code's questions and plans answered from the island (2.4).

## 2.4.0 (2026-11-16)

- **Col Connect**: your iPhone, Home Assistant, a Raspberry Pi or a build machine on your network can now push live
  activities and widgets into the island. Turn it on in Settings, Connect, pair each device (a QR code for your
  phone, a token for the others), and it reaches the same routes as `colctl`. Each device has its own token, kept in
  your Keychain, which you can replace or take back; the list says when each one was last seen. Off until you turn
  it on, it answers only your local network, and Allow and Deny for your agents never leave the Mac. The guide has a
  ready Shortcut, curl and Home Assistant: [docs/connect.md](docs/connect.md).
- **Widgets**: a new Widgets place for your pages shows small cards with a figure, a bar, a few lines and up to three
  buttons, pushed by `colctl widget set`, the local API, Col Connect or an extension, in one documented format. A
  widget dims when its figures are old, and can also show beside the camera. A widget's button calls its address only
  once you have said yes to it, the host shown on its own.
- **Widgets from any web address**: in Settings, Connect, give an address that answers JSON, pick what each field
  shows with key paths such as `{data.temp}`, and see the widget as you type. Col reads it at the interval you choose,
  and only while the widget shows. Tokens for its headers stay in your Keychain and never go to another host.
- **Plans to review**: when Claude Code asks to leave plan mode, the island shows the plan itself, as Markdown you can
  scroll and select, with Approve and Keep Planning.
- **Questions in the island**: when Claude Code asks you a question, the island shows it with its options. Click one
  to answer, or answer in the terminal, which comes forward.
- **Back to the terminal**: click an agent's session in the island and its own tab comes forward in Terminal or
  iTerm2, or its folder's window in VS Code, Cursor, Windsurf or Zed. macOS asks once to let Col select the tab.
- **More extensions**: Countdown, Homebrew Outdated, Docker Containers and Website Status join the examples, and
  `colctl extensions install` checks an extension's manifest and copies it in from a folder or a repository, turned
  off until you have read it.

## 2.3.0 (2026-11-16)

- **The weather**: now, today's high and low and the next hours, with the sky drawn by SF Symbols, in a Weather widget
  you can put on any page, and beside the clock of the Lock Screen when the island shows there. Where you are, or in
  a city you type. It comes from Open-Meteo, which needs no account: Col sends it a position rounded to about a
  kilometre, at most every 30 minutes and only while the weather shows. Off until you turn it on in Settings,
  Weather and tools.
- **Your next meeting**: a few minutes before an event, a countdown in its calendar's colour beside the camera, then
  "Now" as it starts, and Join on the Live page when the event has a call link. Five minutes by default, from one to
  thirty (Settings, Live activities). It takes its place in the order you give the closed island.
- **Mute your microphone from the island**: a Mute button on the Live page while an app listens mutes your Mac's
  default microphone, and the closed island shows a red microphone as long as it stays muted. Unmuting gives back the
  very microphone Col muted, at the level it had, even if another one has become the default; turning the setting
  off or quitting Col unmutes it too. If you like, ⌃⌥⌘M does the same from any app (Settings, Shortcuts and
  gestures).
- **Caps Lock and the keyboard backlight**: Caps Lock on or off for a moment, if you turn it on, and the keyboard
  backlight's level as you press its keys, like volume and brightness. The backlight follows your choice for the
  volume and brightness displays.
- **Your accessories' batteries**: a Devices widget shows your mouse, keyboard, trackpad and game controller with
  their battery, and the island says so when one falls under 15 %.
- **Pomodoro**: focus, then a break, counted in the wings like the timer, with a gentle sound when each ends and
  today's sessions counted. In the Tools page beside the timer, or as a widget. 25 and 5 minutes, or your own.
- **Tools for files on the shelf**: from a file's menu, convert an image to PNG, JPEG or HEIC, halve it or bring a
  Retina capture to 1x, compress files into a .zip, or copy the text of an image. Everything runs on your Mac, and
  what the tools make lands beside the original and on the shelf, under a name of its own: never over another file.
- **Search your copies**: a search field above the clipboard history finds a copy by its words or the app it came
  from. The island takes the keyboard only while you type, and Return copies the first match.
- **The graphics processor** on the System page, beside the processor, measured only while you look.
- **Keys let go as they should**: when Col shows the volume or brightness, the key's release now always reaches
  macOS, so Control Center and other apps no longer wait for it.

## 2.2.0 (2026-11-16)

- **Lyrics on the Lock Screen**: while the Mac is locked and music plays, the lyrics show large under the clock, the
  line being sung bright, the one before and the ones to come dim around it, each line gliding into place as the song
  moves on. Long instrumental passages breathe three dots. The cover, blurred and darkened, sits behind the words so
  they read on any wallpaper (a deep shade of its colour with Reduce Transparency), and the controls stay at the foot.
  The lyrics keep between the clock and your picture, never over the password field. Settings, Music and lyrics; it
  relies on Show on the Lock Screen, and so on private macOS functions.
- **The Lock Screen on recent macOS**: Col read the number of its Lock Screen space in half the room macOS gives it,
  which kept the widgets off the Lock Screen on recent versions; it now reads it whole. If macOS one day lacks what
  the feature needs, Settings says so instead of offering a switch that does nothing.
- **Lyrics on the desktop**: the line being sung, large, with the next one smaller below it, above your wallpaper and
  below your icons and every window, in the centre or lower left, centre or right, in three sizes. Clicks go through
  it, it never takes the focus, it shows only while music plays with synced lyrics, and it fades away a few seconds
  after a pause. It follows Hide the island from screenshots and recordings. Off by default; Settings, Music and
  lyrics.
- **Word by word**: lyrics timed word by word fill as they are sung, from left to right, in the island, on the Lock
  Screen and on the desktop. A word sung in several pieces fills as one word, and lyrics written without spaces fill
  piece by piece. With Reduce Motion, each word lights up whole. Lyrics timed line by line show as before.
- **Lyrics that are off**: a ⋯ button on the lyrics in the island shows them half a second sooner or later at a time,
  until they meet the voice, or back on time. Not the right lyrics? Choose among the other recordings LRCLIB has for
  the song, synced ones first, with their length and album. Or hide the lyrics of that song. Each choice is kept for
  that song only, everywhere its lyrics show; hidden songs are listed in Settings, Music and lyrics, to show them
  again. Choosing asks LRCLIB with the same title and artist as before, and nothing else.
- **Bars that follow the sound**: the bars beside the camera can move with the music itself, and a small spectrum
  joins the player in the open island. Col listens to the player's sound (or the Mac's, when the player's own cannot
  be told apart) and analyses it as it plays: nothing is recorded, kept or sent. The bars listen only while they show
  and music plays, and use about 1.5 % of one core then. macOS asks for System Audio Recording when you turn it on,
  and only then; until you allow it, the bars dance on their own, as before. Off by default; Settings, Music and
  lyrics. Needs macOS 14.2 or later.
- **When Col cannot see the menu bar**: without Device Control and Data Access (Accessibility before macOS 27), Col
  cannot tell where the menus and icons are. The wings now stay narrow then, room for an icon, instead of reaching
  over what they cannot see, and the island says so once, with a button that opens the right place in System Settings.

## 2.1.0 (2026-11-16)

- **Made for macOS 27**: macOS 27 draws every menu bar icon in one place and puts its own » button for hidden icons
  right beside the notch. Col now watches that menu bar and measures it again the moment an icon comes or goes, so
  its wings never cover the » button, an icon or a menu. The wings also leave room for the island's rounded edges
  and for its swell under the pointer, which used to reach a few points over the first icon. When there is no room
  on one side, the activity keeps a single wing on the other; a line of text too long for that wing gives way to its
  icon.
- **A pill on screens without a notch**: on an external display or a Mac without a notch, the island is now a small
  black pill inside the menu bar, clear of the top edge, the way the iPhone's island sits in its status bar. It
  stretches to show what is happening and opens into a card with four round corners. Prefer Col's notch, or the
  larger capsule below the menu bar? Settings, Appearance, Shape. Turn off "Show the island when nothing happens" to
  see it only when something happens. When an app's menus reach the middle of the menu bar, the pill steps out of
  their way.
- **Below the menu bar, even with a notch**: on a Mac whose notch area already shows something, such as its own
  Dynamic Island, the island can float below the menu bar instead (Settings, Appearance, Shape).
- **Wings as wide as you like**: choose how far the closed island may reach beside the camera, Narrow, Standard or
  Wide (Settings, Appearance, Shape). Whatever the choice, it never covers a menu or an icon.
- **Long lines glide**: a song title or a lyric too long for its wing glides across it, held still at each end,
  instead of ending with an ellipsis. With Reduce Motion, it still ends with an ellipsis.
- **Step aside for some apps**: choose apps in front of which the island hides, as it does in full screen
  (Settings, General). Volume, alerts and requests still show.
- **Open and close from a link**: `col://open`, `col://open?page=live` and `col://close`, for Shortcuts and scripts.
- **macOS 27 names**: the permission Col asks for its wings and its volume display is called Device Control and Data
  Access on macOS 27, and Col now says so.

## 2.0.0 (2026-10-03)

- **Islet is now Col**: the same app under a shorter name. A col is the pass between two peaks, and the notch is one.
  The update takes care of everything: the app takes its new name in Applications, and your settings, permissions,
  pages and extensions stay as they were. `islet://` links, the `islet` command and the hooks your agents already
  call keep working; in a terminal, the command is now `colctl`, since macOS already has a `col`. If you installed
  Islet with Homebrew, the app keeps its old name so Homebrew can still upgrade and remove it, and
  `brew upgrade --cask --greedy col` gives you Col.app. The icon and the website now light the notch in macOS blue.
- **New settings**: a bigger window that opens below the island instead of under it, grouped panes with a search
  field, and headers that stay put while the settings scroll beneath them. Appearance and Pages show your own island,
  drawn by Col itself on your wallpaper with what it shows right now, and every change of size or glass also plays
  on the notch. While the settings are open, Col has a Dock icon and menus, so ⌘Tab, copy and paste work as anywhere.
- **Synced lyrics**: the words of the song beside the player, line by line, the way Apple Music shows them, whatever
  plays (Spotify, Apple Music, Deezer, your browser). Tap a line to jump there; long instrumental passages breathe
  three dots. Optionally, the line being sung in the closed island. Lyrics come from LRCLIB, an open database: only
  the title, the artist, the album and the length of the track are sent, and the answer is kept on your Mac. Your own
  `.lrc` files take precedence. Settings, Music and lyrics. Lyrics are on in a new install, where the welcome shows
  the choice; after an update from Islet they stay off until you turn them on.
- **The prompter, in the notch**: Souffleur joins Col. Your script comes out of the notch right under the camera
  and rolls at the pace of your voice: it waits when you stop talking (Voice Pace), follows your words one by one
  (Voice Follow), rolls at a steady pace, or moves only when you move it. It lives on a page of the island with its
  play button, has its own Scripts window and its own pane in Settings, and stays out of screenshots, recordings and
  calls. While it is out, the island steps aside and comes back after the take. Drive it with ⌃⌥⌘P and its other
  shortcuts, a presentation clicker, your phone, Shortcuts actions or `col://prompter/…` links. If you used
  Souffleur, your scripts and settings carry over, and its `souffleur://` links keep working. Your phone stays paired,
  and its remote waits until you turn it on in Settings, Prompter. Souffleur itself, still open beside Col, is asked
  to quit so that your shortcuts drive only one prompter, and the island says once that it can go to the Trash.
- **Pages you compose**: each page of the open island holds one widget across it or two side by side, and each place
  can stack several widgets: the island shows the first one that has something to show. Home now puts the player
  beside the song's lyrics, and the clock beside your agenda while nothing plays. Add, rename, reorder and remove
  pages in Settings, Pages, where the island shows the page as you edit it. Your pages from Islet 1 carry over, and
  the AI and prompter pages join them.
- **What the closed island shows first**: when several things run at once, the order is yours (Settings, Live
  activities). Volume, brightness, alerts and requests still come first.
- **AI apps, all of them**: Col recognizes the AI apps on your Mac (Claude, ChatGPT, Gemini, Perplexity, Grok Bot,
  Cursor, VS Code, Zed, Ollama, LM Studio and more) with their own icons, and shows the open ones on an AI page of the
  island, a tap away. Add your own AI: an Ollama, LM Studio, llama.cpp or OpenAI-compatible server on this Mac or on
  another machine of your network; the island shows whether it answers, the model it holds and, when the server can
  tell, whether it is generating. Tokens stay in your Keychain. Settings, AI apps.
- **Ask your AI from the island**: a field at the foot of the AI page asks the model you pick on your own servers
  (Ollama, LM Studio, llama.cpp, OpenAI-compatible). The answer comes as the model writes it, Markdown included, with
  its thinking aloud kept out of sight; follow up, copy the answer, or start over. The island takes the keyboard only
  while you type, as Spotlight does. Questions go to that server only and the conversation is never written to disk.
- **Agents show their logo**: Claude Code shows Claude's logo, and Codex, Gemini CLI, Cursor and GitHub Copilot theirs,
  in the closed island, on the Live page, on the AI page and in the settings. The icon of the app installed when there
  is one, else the brand's own logo, which Col carries. When an agent starts waiting for you, its logo hops a few
  times, as in the Dock, then rests (not with Reduce Motion). Each icon is kept only at the size it shows.
- **The whole command before you allow it**: when an agent asks to run a command, the Allow card shows it in full, in
  a fixed-width font you can scroll and select, with spaces, tabs and line breaks made visible. A command too long to
  check there cannot be allowed from the island: the card asks you to answer in the terminal.
- **More pages fit**: six tabs fit beside the camera; with more pages, the tabs become dots, as on the iPhone.
- **Permissions**: one pane says what each permission is for, which feature needs it, and when Reminders and Local
  Network are asked.
- **Extensions keep to their own permissions**: an extension's script no longer inherits Col's Accessibility,
  Microphone, Camera or Calendars permissions; macOS treats it as a program of its own. Extensions still run on their
  schedule, as before.
- **Shortcuts and gestures**: every way to open and drive the island, in one place.
- **Language**: Col follows the language of your Mac, or the one you pick in Settings, General.
- **Your Mac's accent colour**: buttons, switches, selections and what is on take the accent colour chosen in System
  Settings, Appearance, as in Apple's apps, instead of Col's coral. Settings panes keep fixed colours, as in System
  Settings. The prompter's stage light follows the accent too, unless you pick another.
- **A welcome made for your Mac**: Col looks at what the Mac has and starts from there: the song playing with its
  cover, the music apps, the headphones connected, the battery, the AI apps and coding agents with their logos (connect
  each agent in one click), your next event once you allow the calendars. Each feature starts on when the Mac has what
  it needs, and a permission is asked on the line that needs it, its result shown at once. Then your island, with the
  pages your choices make, plays on your own wallpaper with what is really happening, and an example of an agent asking
  for permission.
- **A first hello in every language**: on first launch the island says hello in your Mac's language, even one Col
  does not speak yet, then in others, from Japanese to Arabic, each word giving way to the next in a soft blur, and
  back to yours. The welcome window is born out of the island, and at the end goes back into the notch while the
  island says "Let's go". With Reduce Motion, simple fades.
- **One island**: a second copy of Col, opened from Downloads or from a build folder, hands over to the one already
  running instead of drawing a second island and taking its connection to your agents.
- **Long lines beside the camera**: a line too long for its wing, a song's title or the lyric being sung, showed
  nothing at all. It now ends with an ellipsis.

## 1.2.0 (2026-09-28)

- **GitHub Copilot in VS Code**, contributed by [@BonnetAdam](https://github.com/BonnetAdam): Copilot's agent sessions
  show in the notch like the other agents, with the project, the tool it runs, and Done when an answer is complete,
  through VS Code's own hooks. Connect it in Settings, Developers, or with `islet hooks install --agent copilot`. Islet
  only watches: VS Code keeps each session's own permission mode.
- **Agents**: each has its own symbol in the notch (Claude Code keeps the sparkle), and two permission requests from
  one session no longer cancel each other (also by @BonnetAdam). A request answered in the terminal leaves the island
  once its tool has run.

## 1.1.0 (2026-09-27)

- **Liquid Glass**: on macOS 26, the open island stays black where it meets the notch and melts into glass toward its
  lower edge, so it sits on your desktop instead of covering it. Choose it in Settings, Island, Liquid Glass, as macOS
  lets you choose for its own glass: Liquid (the default: clear glass that magnifies and bends what lies behind it
  along its edges, like a thick pane), Transparent (the desktop seen through, lightly blurred and dimmed), Tinted
  (Apple's frosted Liquid Glass) or Black. It stays black when Reduce transparency is on.
- **Fixed**: the battery percentage no longer breaks over two lines when the Live tab shares the top bar.

## 1.0.0 (2026-09-27)

The first release of Islet: a Dynamic Island for the MacBook notch, free and open source under the MIT License.

- **Now playing**: artwork, scrubber, controls and output picker in the island; the track peeks in the wings when it
  changes, and a swipe on the closed island skips it.
- **AI agents**: Claude Code, Codex, Gemini CLI and Cursor sessions show in the notch while they work; Claude Code's
  and Codex's permission requests get Allow and Deny buttons. No account, no login: connect each agent in one click
  from Settings. Any other agent or script reports with `islet agent`.
- **Programmable**: an `islet` command, a local API, an `islet://` URL scheme and Shortcuts actions push your own live
  activities; extensions add more.
- **Privacy**: a green or orange light when the camera or the microphone is in use, and which app is using it.
- **Every Mac**: on displays without a notch, Islet floats under the menu bar. It never covers a menu or a menu bar
  icon: when an app's menus reach the notch, the activity keeps a single wing on the free side.
- **AirPods, by model**: AirPods, AirPods Pro, AirPods Max and Beats recognised from the model they report, each
  with its own card and battery.
- **The rest of the island**: headphone battery, volume and brightness, charging, a shelf for files,
  clipboard history with pins, agenda and reminders, timers, a mirror, a color picker, system stats, keep awake,
  downloads.
- **Settings and onboarding**: turn each module on or off, reorder the pages, choose the size and the motion, and meet
  Islet in a short guided tour that asks only for the permissions your modules need.
- **Updates**: Islet checks for updates with Sparkle; every update is EdDSA-signed and notarized by Apple.
