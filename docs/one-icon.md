# One icon

Battery, Wi-Fi, volume and more, folded into a single icon of the menu bar. Point at it and it unfolds into one icon
per reading; click it and a panel opens. It is off until you turn it on, in Settings, One icon.

Once it is there, macOS's own icons can go, to save their room: **Take out macOS's own icons**, on the same page, takes
the battery, Wi-Fi, sound and Bluetooth ones out of the menu bar while the one icon shows the same reading, folded or
unfolded. They come back as they were when you turn this off, turn the one icon off, or quit Col. It is off until you
ask: these are macOS's own settings, the ones its Menu Bar page writes. If Col ends without putting them back, its next
launch does, or that page of macOS's settings. Before macOS 27, which follows them at once, Col opens that page instead.

The first time, the icon lands at the right end, beside Control Centre. Hold Command and drag it to put it elsewhere:
macOS remembers its place.

## Reading it

The icon has three places, and each holds the reading you choose, or nothing:

| Place | At first | How it speaks |
|---|---|---|
| The ring | Battery | It fills, with its figure on top, and a bolt beside it while the Mac is plugged in |
| The centre | Wi-Fi | The symbol with its strength, or the figure for what has no symbol that tells |
| Four dots | Volume | One dot per quarter; for Bluetooth, one per connected device |

There are eight readings: battery, Wi-Fi, Bluetooth, volume, network activity, memory, processor, disk. One that is
already in the icon changes places when you pick it elsewhere, so the icon never says the same thing twice.

The ring keeps the menu bar's own colour, and takes one when it has something to say, as macOS's battery does: green
on the adapter, yellow in Low Power Mode, red at 20 % and below; orange, then red, for a memory, a processor or a disk
nearly full. Nine other colours are in Settings, with three sizes.

For two seconds it also shows what just changed: the volume you turn, the charger you plug in, the headphones that
connect.

## The panel

The list gives each reading on one line, and a click opens its page:

- **Battery**: time left, the charge limit (where macOS has one), Low Power Mode, capacity, cycles, temperature.
- **Wi-Fi**: its switch, the signal, the channel and the speed, the networks around and joining one of them.
- **Bluetooth**: the connected devices with their batteries, and the paired ones, to connect with a click.
- **Volume**: the level, mute, and the output.
- **Network activity**: the last minute, down and up, the connection and the Mac's address on it.
- **Memory**, **Processor**, **Disk**: what fills them, the last minute, the load, the disks and their free space.

A right-click on the icon switches profile. Four come with Col (Everyday, Work, Travel, Minimal); save your own from
Settings. Every reading has two switches, one for the unfolded icon and one for the panel.

## What it reads

Only what shows. The battery, the volume, the Wi-Fi and Bluetooth tell Col when they change. The others are sampled:
every second while you look, every three seconds for the network and the processor in the folded icon, ten for the
memory, sixty for the disk, and never for a reading that is neither in the icon nor in the open panel. Off, nothing of
it runs.

Two pages need a permission, asked only when you press their button:

- **Location**, for the names of the Wi-Fi networks: macOS gives them only to apps allowed to use it. Col reads no
  position for this, and the names go nowhere.
- **Bluetooth**, for the devices and their batteries.

The password of a network you join goes to macOS, and Col does not keep it.

## In the code

`ColCore/OneIcon.swift` holds the rules (the ring's openings, the dots, the colours, the setup and its profiles),
tested without a menu bar. `ColShell/MenuBar/OneIcon/` holds the rest: `MacReadings` and its two readers,
`OneIconDrawing` and `OneIconComposer` (the mark), `OneIcon` (the status item, its folding and its moments),
`OneIconPanel` and `OneIconPages`. To see it all drawn to files, in light and in dark:

```sh
COL_PICTURES=/tmp/one-icon swift test --package-path Packages/ColKit --filter OneIconPictures
```
