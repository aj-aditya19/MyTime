import { getSession, pushDay, dayKey } from "./firebase.js";

const IDLE_SECONDS = 120;
const MAX_CREDIT_MS = 120000;

chrome.idle.setDetectionInterval(IDLE_SECONDS);

let chain = Promise.resolve();
const enqueue = (fn) => (chain = chain.then(fn).catch((e) => console.error(e)));

function setup() {
  chrome.alarms.create("tick", { periodInMinutes: 1 });
  chrome.alarms.create("sync", { periodInMinutes: 2 });
}

chrome.runtime.onInstalled.addListener(() => {
  setup();
  enqueue(async () => {
    await chrome.storage.local.set({ cur: null });
    await tick();
  });
});
chrome.runtime.onStartup.addListener(() => {
  setup();
  enqueue(async () => {
    await chrome.storage.local.set({ cur: null });
    await tick();
  });
});

chrome.tabs.onActivated.addListener(() => enqueue(tick));
chrome.tabs.onUpdated.addListener((_id, info) => {
  if (info.url || info.status === "complete") enqueue(tick);
});
chrome.windows.onFocusChanged.addListener(() => enqueue(tick));
chrome.idle.onStateChanged.addListener(() => enqueue(tick));
chrome.alarms.onAlarm.addListener((a) => {
  if (a.name === "tick") enqueue(tick);
  if (a.name === "sync") enqueue(() => syncNow(false));
});
chrome.runtime.onMessage.addListener((msg, _sender, send) => {
  if (msg?.type === "sync") {
    enqueue(() => syncNow(!!msg.full)).then(() => send({ ok: true }));
    return true;
  }
  if (msg?.type === "tick") {
    enqueue(tick).then(() => send({ ok: true }));
    return true;
  }
  return false;
});

async function currentSite() {
  let win;

  try {
    win = await chrome.windows.getLastFocused({ populate: true });
  } catch {
    return null;
  }

  if (!win || !win.focused || win.incognito) {
    return null;
  }

  const tab = (win.tabs || []).find((t) => t.active);

  if (!tab || !tab.url) {
    return null;
  }

  let url;

  try {
    url = new URL(tab.url);
  } catch {
    return null;
  }

  if (!["http:", "https:"].includes(url.protocol)) {
    return null;
  }

  const state = await chrome.idle.queryState(IDLE_SECONDS);

  if (state !== "active") {
    return null;
  }

  return url.hostname.replace(/^www\./, "");
}

async function tick() {
  const now = Date.now();
  const { cur, paused } = await chrome.storage.local.get(["cur", "paused"]);
  if (cur && cur.site) {
    const elapsed = Math.min(now - cur.t, MAX_CREDIT_MS);
    if (elapsed > 0) await credit(cur.site, elapsed, now);
  }
  const site = paused ? null : await currentSite();
  await chrome.storage.local.set({ cur: site ? { site, t: now } : null });
}

async function credit(site, ms, now) {
  const day = dayKey(new Date(now));
  const { usage = {}, dirty = [] } = await chrome.storage.local.get([
    "usage",
    "dirty",
  ]);
  usage[day] = usage[day] || {};
  usage[day][site] = (usage[day][site] || 0) + ms;
  if (!dirty.includes(day)) dirty.push(day);
  await chrome.storage.local.set({ usage, dirty });
}

async function syncNow(full) {
  const session = await getSession();
  if (!session) return;
  try {
    const { usage = {}, dirty = [] } = await chrome.storage.local.get([
      "usage",
      "dirty",
    ]);
    const days = new Set(full ? Object.keys(usage) : dirty);
    days.add(dayKey(new Date()));
    for (const day of days) {
      const ms = usage[day];
      if (!ms) continue;
      const apps = {};
      for (const [site, v] of Object.entries(ms)) {
        const secs = Math.round(v / 1000);
        if (secs > 0) apps[site] = secs;
      }
      if (Object.keys(apps).length === 0) continue;
      await pushDay(day, apps);
    }
    const cutoff = dayKey(new Date(Date.now() - 120 * 86400000));
    for (const d of Object.keys(usage)) if (d < cutoff) delete usage[d];
    await chrome.storage.local.set({
      usage,
      dirty: [],
      lastSync: Date.now(),
      lastError: null,
    });
  } catch (e) {
    await chrome.storage.local.set({ lastError: e.message || String(e) });
  }
}
