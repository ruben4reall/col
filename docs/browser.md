# Col for Zen

Col's extension for [Zen](https://zen-browser.app) shows the browser's downloads in the island: the file's name, its
progress, what is received of its size and the time left, then a check mark when it is done. A download that fails
shows in red for a few seconds; one you cancel just leaves.

Col can already see downloads without it (Settings, Live Activities, Downloads in progress), from the files browsers
write in the Downloads folder: it knows that something downloads, not what nor how far. With the extension, Col needs
no access to the Downloads folder, and downloads saved anywhere else show too. When both see the same file, the
extension's view wins and it shows once.

## Connect Zen

1. Zen adds extensions from outside its catalogue only once you allow it. In Zen, open `about:config`, search
   `xpinstall.signatures.required` and set it to `false`.
2. In Col: Settings, Live Activities, Browser, **Connect Zen…**. Col writes the file Zen looks for, then opens the
   extension in Zen, which asks before adding it.

**Disconnect** removes that file: the extension stays in Zen but reaches nothing. Remove the extension itself from
Zen's Add-ons and Themes page.

## What passes, and what does not

- The extension talks to `colctl`, which Zen starts as a native messaging host named `ch.rubencatalao.col`. The file
  that names it, `ch.rubencatalao.col.json`, is written in `~/Library/Application Support/Mozilla/NativeMessagingHosts`,
  where Firefox reads it, and in `~/Library/Application Support/zen/NativeMessagingHosts` when Zen is on the Mac. It
  lets only Col's extension, `col@rubencatalao.ch`, start the host.
- Through that host, a browser can only show, finish or remove its own activities, named `browser-…`. It cannot reach
  anything else of [Col's API](api.md): not the AI apps' requests, not the widgets, not Col's extensions.
- Downloads of private windows are never reported.
- Nothing leaves the Mac: the host speaks to Col over its local socket.
- With no download left, the extension lets the host go after 30 seconds: nothing of Col runs while Zen idles.

## Firefox

The extension is a Firefox extension, and the host works for Firefox the same way. Firefox, though, only adds
extensions signed by Mozilla, and this one is not signed yet.

## For developers

The extension lives in `BrowserExtension/`, and Col's build packs it as `Contents/Resources/Col.xpi`. To try a change,
open `about:debugging` in Zen, This Zen, **Load Temporary Add-on…**, and pick `BrowserExtension/manifest.json`.

The host takes one message at a time, each a 32-bit length in the Mac's byte order followed by that many bytes of JSON,
and answers each the same way:

| Message | What Col does |
|---|---|
| `{"seq": 1, "action": "status"}` | answers `{"seq": 1, "ok": true}` when Col runs |
| `{"action": "push", "activity": {"id": "download-7", "title": "Report.pdf", "progress": 0.5}}` | shows `browser-download-7`, an [activity](api.md#what-an-activity-shows) |
| `{"action": "done", "id": "download-7", "text": "Downloaded"}` | a check mark, then it leaves |
| `{"action": "remove", "id": "download-7"}` | takes it away |

An id holds letters, digits, `-`, `_` and `.`. A refused message answers `{"ok": false, "error": "…"}`; with Col not
running, the error is `notRunning`.
