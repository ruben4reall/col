"use strict";

// Col for Zen: the browser's downloads in Col's island, with their name, their progress and the time left. The
// extension speaks to Col through `colctl`, which the browser starts as the native messaging host below, and which
// passes on nothing but these downloads (docs/browser.md). Downloads of private windows are never reported.

const HOST = "ch.rubencatalao.col";
const POLL_MS = 1000;
// An unchanged download is sent again this often, well inside its time to live.
const REFRESH_MS = 10000;
// Seconds an activity lasts unless sent again: a browser that quits mid-download leaves nothing behind for long.
const TTL = 30;
const FAILED_TTL = 8;
// Col missing, or not connected to this browser yet: try again after a minute.
const RETRY_MS = 60000;
// With no download left, the host is let go after this long: nothing of Col runs while the browser idles.
const IDLE_MS = 30000;

const locale = browser.i18n.getUILanguage();
const text = (name, substitutions) => browser.i18n.getMessage(name, substitutions);

/** Download id → { sent: what was last sent, sentAt, bytes, at, speed }. */
const tracked = new Map();
let port = null;
let retryAt = 0;
let poller = null;
let idleTimer = null;

// MARK: The host

function send(message) {
  if (!port) {
    if (Date.now() < retryAt) return;
    try {
      port = browser.runtime.connectNative(HOST);
    } catch (error) {
      retryAt = Date.now() + RETRY_MS;
      return;
    }
    const opened = port;
    opened.onDisconnect.addListener(() => {
      if (opened.error) retryAt = Date.now() + RETRY_MS;
      if (port === opened) port = null;
    });
    opened.onMessage.addListener(() => {});
  }
  port.postMessage(message);
}

function letHostGoWhenIdle() {
  clearTimeout(idleTimer);
  idleTimer = setTimeout(() => {
    if (tracked.size > 0 || !port) return;
    port.disconnect();
    port = null;
  }, IDLE_MS);
}

// MARK: What a download shows

function fileName(item) {
  const name = (item.filename || "").split(/[\\/]/).pop();
  if (name) return name;
  // Not named yet: the last part of the address, or its host.
  const last = (item.url || "").split(/[?#]/)[0].split("/").filter(Boolean).pop() || "";
  try {
    return decodeURIComponent(last) || item.url;
  } catch (error) {
    return last || item.url;
  }
}

const sizeUnits = ["byte", "kilobyte", "megabyte", "gigabyte", "terabyte"];

function size(bytes) {
  let value = Math.max(0, bytes);
  let unit = 0;
  while (value >= 1000 && unit < sizeUnits.length - 1) {
    value /= 1000;
    unit += 1;
  }
  return new Intl.NumberFormat(locale, {
    style: "unit", unit: sizeUnits[unit], unitDisplay: "short", maximumFractionDigits: unit < 2 ? 0 : 1,
  }).format(value);
}

function duration(seconds) {
  const [value, unit] = seconds < 60 ? [Math.max(1, Math.round(seconds)), "second"]
    : seconds < 3600 ? [Math.round(seconds / 60), "minute"]
    : [Math.round(seconds / 360) / 10, "hour"];
  return new Intl.NumberFormat(locale, { style: "unit", unit, unitDisplay: "short", maximumFractionDigits: 1 }).format(value);
}

function totalOf(item) {
  if (item.totalBytes > 0) return item.totalBytes;
  if (item.fileSize > 0) return item.fileSize;
  return 0;
}

/** Bytes per second, smoothed over the last seconds so the time left does not jump. */
function measure(entry, item, now) {
  if (entry.at !== undefined && now > entry.at) {
    const speed = Math.max(0, item.bytesReceived - entry.bytes) / ((now - entry.at) / 1000);
    entry.speed = entry.speed === undefined ? speed : entry.speed * 0.7 + speed * 0.3;
  }
  entry.bytes = item.bytesReceived;
  entry.at = now;
}

function activity(item, entry) {
  const total = totalOf(item);
  const fraction = total ? Math.min(1, item.bytesReceived / total) : undefined;
  const parts = [total ? text("sizeOf", [size(item.bytesReceived), size(total)]) : size(item.bytesReceived)];
  if (item.paused) {
    parts.push(text("paused"));
  } else if (total && entry.speed > 0) {
    parts.push(text("timeLeft", [duration((total - item.bytesReceived) / entry.speed)]));
  }
  return {
    id: "download-" + item.id,
    title: fileName(item),
    subtitle: parts.join(" · "),
    symbol: item.paused ? "pause.circle.fill" : "arrow.down.circle.fill",
    tint: "blue",
    progress: fraction,
    text: fraction === undefined ? size(item.bytesReceived) : undefined,
    priority: "standard",
    ttl: TTL,
  };
}

// MARK: Following downloads

function follow(item, now = Date.now()) {
  if (item.incognito || item.state !== "in_progress") return;
  let entry = tracked.get(item.id);
  if (!entry) {
    entry = {};
    tracked.set(item.id, entry);
    clearTimeout(idleTimer);
  }
  measure(entry, item, now);
  const shown = activity(item, entry);
  const key = [shown.title, shown.symbol, shown.progress === undefined ? shown.text : Math.round(shown.progress * 100)].join("|");
  if (key !== entry.sent || now - entry.sentAt >= REFRESH_MS || (entry.subtitle !== shown.subtitle && now - entry.sentAt >= 2000)) {
    send({ action: "push", activity: shown });
    entry.sent = key;
    entry.subtitle = shown.subtitle;
    entry.sentAt = now;
  }
  startPolling();
}

function settle(item) {
  if (!tracked.has(item.id)) return;
  tracked.delete(item.id);
  const id = "download-" + item.id;
  if (item.state === "complete") {
    send({ action: "done", id, text: text("downloaded") });
  } else if (item.state === "interrupted" && item.error !== "USER_CANCELED") {
    send({
      action: "push",
      activity: {
        id, title: fileName(item), subtitle: text("failed"), symbol: "exclamationmark.triangle.fill", tint: "red",
        text: text("failed"), priority: "standard", ttl: FAILED_TTL,
      },
    });
  } else {
    send({ action: "remove", id });
  }
  if (tracked.size === 0) letHostGoWhenIdle();
}

function startPolling() {
  if (poller) return;
  poller = setInterval(poll, POLL_MS);
}

async function poll() {
  const running = await browser.downloads.search({ state: "in_progress" });
  const now = Date.now();
  const seen = new Set();
  for (const item of running) {
    seen.add(item.id);
    follow(item, now);
  }
  // Anything that finished between two events and was not reported.
  for (const id of [...tracked.keys()].filter((id) => !seen.has(id))) {
    const [item] = await browser.downloads.search({ id });
    if (item) settle(item); else settle({ id, state: "interrupted", error: "USER_CANCELED" });
  }
  if (tracked.size === 0) {
    clearInterval(poller);
    poller = null;
  }
}

browser.downloads.onCreated.addListener((item) => follow(item));

browser.downloads.onChanged.addListener(async (delta) => {
  if (!delta.state && !delta.paused && !delta.filename) return;
  const [item] = await browser.downloads.search({ id: delta.id });
  if (!item) return;
  if (item.state === "in_progress") follow(item); else settle(item);
});

browser.downloads.onErased.addListener((id) => settle({ id, state: "interrupted", error: "USER_CANCELED" }));

// Downloads already running when the browser starts, or when the extension is installed.
poll();
