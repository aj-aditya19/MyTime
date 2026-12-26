import * as fb from "./firebase.js";

const $ = (id) => document.getElementById(id);
const ICON = { windows: "🖥️", android: "📱", chrome: "🌐" };
const state = {
  days: 1,
  device: "all",
  session: null,
  offlineMode: false,
  data: [],
  devices: [],
  error: "",
};

if (new URLSearchParams(location.search).has("tab"))
  document.body.classList.add("wide");

function fmt(sec) {
  if (sec < 60) return sec <= 0 ? "0m" : "<1m";
  const h = Math.floor(sec / 3600),
    m = Math.floor((sec % 3600) / 60);
  return h ? `${h}h ${String(m).padStart(2, "0")}m` : `${m}m`;
}

function el(tag, cls, text) {
  const n = document.createElement(tag);
  if (cls) n.className = cls;
  if (text !== undefined) n.textContent = text;
  return n;
}

async function loadData() {
  const now = new Date();
  const to = fb.dayKey(now);
  const from = fb.dayKey(new Date(now.getTime() - (state.days - 1) * 86400000));
  const device = await fb.getDevice();
  const {
    usage = {},
    lastSync,
    lastError,
  } = await chrome.storage.local.get(["usage", "lastSync", "lastError"]);

  const entries = [];
  for (const [day, sites] of Object.entries(usage)) {
    if (day < from || day > to) continue;
    for (const [app, ms] of Object.entries(sites)) {
      const seconds = Math.round(ms / 1000);
      if (seconds > 0)
        entries.push({
          day,
          deviceId: device.id,
          deviceType: "chrome",
          deviceName: device.name,
          app,
          seconds,
        });
    }
  }

  state.error = "";
  if (state.session) {
    try {
      const remote = await fb.queryRange(from, to);
      entries.push(...remote.filter((e) => e.deviceId !== device.id)); // this browser: use fresh local numbers
    } catch (e) {
      state.error =
        e.code === "NETWORK"
          ? "Offline - showing this browser only."
          : e.message;
    }
  }
  state.data = collapse(entries, device);
  state.lastSync = lastSync;
  state.lastError = lastError;

  const seen = new Map();
  for (const e of state.data)
    if (!seen.has(e.deviceId))
      seen.set(e.deviceId, {
        id: e.deviceId,
        type: e.deviceType,
        name: e.deviceName,
      });
  state.devices = [...seen.values()];
  if (state.device !== "all" && !seen.has(state.device)) state.device = "all";
}

// Same device name + same type = ONE device (new login, reinstall, cleared data), like in the app.
// Only the view is merged; nothing is deleted. Records of the same day+app from different ids:
//   windows / android: copies of the same usage            -> biggest value
//   chrome: a reinstalled extension restarts from zero     -> values are added
function collapse(entries, own) {
  const keyOf = (type, name) => `${type}|${String(name).trim().toLowerCase()}`;
  const ownKey = keyOf(own.type, own.name);

  // this browser's own id always belongs to its own group (even with an old name)
  const groups = new Map();
  for (const e of entries) {
    const k =
      e.deviceId === own.id ? ownKey : keyOf(e.deviceType, e.deviceName);
    if (!groups.has(k)) groups.set(k, []);
    groups.get(k).push(e);
  }

  const out = [];
  for (const [k, g] of groups) {
    const type = g[0].deviceType;
    const ids = new Set(g.map((e) => e.deviceId));
    // same result on every load: own id, otherwise the smallest id
    const id = k === ownKey ? own.id : [...ids].sort()[0];
    const name =
      k === ownKey ? own.name : g.find((e) => e.deviceId === id).deviceName;

    const cells = new Map(); // "day|app" -> Map(deviceId -> seconds); inside ONE id the biggest wins
    for (const e of g) {
      const key = `${e.day}|${e.app}`;
      if (!cells.has(key)) cells.set(key, new Map());
      const c = cells.get(key);
      c.set(e.deviceId, Math.max(c.get(e.deviceId) || 0, e.seconds));
    }
    for (const [key, byId] of cells) {
      const n = key.indexOf("|");
      const vals = [...byId.values()];
      const seconds =
        type === "chrome" ? vals.reduce((a, b) => a + b, 0) : Math.max(...vals);
      out.push({
        day: key.slice(0, n),
        deviceId: id,
        deviceType: type,
        deviceName: name,
        app: key.slice(n + 1),
        seconds,
      });
    }
  }
  return out;
}

// ---- render -----------------------------------------------------------------

function render() {
  const hasWindows = state.data.some((e) => e.deviceType === "windows");
  let rows =
    state.device === "all"
      ? state.data
      : state.data.filter((e) => e.deviceId === state.device);
  // websites are part of the PC's Chrome time: do not add them on top of it
  if (state.device === "all" && hasWindows)
    rows = rows.filter((e) => e.deviceType !== "chrome");
  const total = rows.reduce((s, e) => s + e.seconds, 0);

  // subtitle
  const when = state.lastSync
    ? new Date(state.lastSync).toLocaleTimeString([], {
        hour: "2-digit",
        minute: "2-digit",
      })
    : null;
  $("sub").textContent = state.session
    ? `${state.session.email}${when ? " · synced " + when : ""}`
    : "Not signed in - this browser only";

  // range buttons
  for (const b of $("range").children)
    b.classList.toggle("on", Number(b.dataset.d) === state.days);

  // device chips
  const chips = $("chips");
  chips.replaceChildren();
  if (state.devices.length > 1) {
    const mk = (id, label) => {
      const b = el(
        "button",
        "chip" + (state.device === id ? " on" : ""),
        label,
      );
      b.onclick = () => {
        state.device = id;
        render();
      };
      return b;
    };
    chips.append(mk("all", "All devices"));
    for (const d of state.devices)
      chips.append(mk(d.id, `${ICON[d.type] || "💻"} ${d.name}`));
  }

  // hero
  const byApp = new Map();
  for (const e of rows) {
    const v = byApp.get(e.app) || { secs: 0, types: new Set() };
    v.secs += e.seconds;
    v.types.add(e.deviceType);
    byApp.set(e.app, v);
  }
  const apps = [...byApp.entries()].sort((a, b) => b[1].secs - a[1].secs);
  $("total").textContent = fmt(total);
  $("topline").textContent = apps.length
    ? `Most used: ${apps[0][0]} · ${fmt(apps[0][1].secs)}`
    : "Nothing tracked yet";

  // list
  const list = $("list");
  list.replaceChildren();
  if (!apps.length)
    list.append(
      el(
        "div",
        "empty muted",
        "No data yet. Browse for a minute and reopen this popup.",
      ),
    );
  const max = apps.length ? apps[0][1].secs : 1;
  for (const [name, v] of apps.slice(
    0,
    document.body.classList.contains("wide") ? 60 : 12,
  )) {
    const item = el("div", "item");
    const line = el("div", "line");
    const icons = [...v.types]
      .sort()
      .map((t) => ICON[t] || "💻")
      .join(" ");
    line.append(
      el("span", "name", `${name}  ${icons}`),
      el("span", "time", fmt(v.secs)),
    );
    const bar = el("div", "bar");
    const fill = el("div");
    fill.style.width = `${Math.max(2, (v.secs / max) * 100)}%`;
    bar.append(fill);
    item.append(line, bar);
    list.append(item);
  }

  // websites, shown separately when a PC is present
  const webs = $("webs");
  webs.replaceChildren();
  if (state.device === "all" && hasWindows) {
    const m = new Map();
    for (const e of state.data)
      if (e.deviceType === "chrome")
        m.set(e.app, (m.get(e.app) || 0) + e.seconds);
    const sites = [...m.entries()]
      .sort((a, b) => b[1] - a[1])
      .slice(0, document.body.classList.contains("wide") ? 20 : 6);
    if (sites.length) {
      webs.append(
        el("div", "sect", "Top websites"),
        el(
          "div",
          "muted small",
          "Part of your browser time above, so it is not counted twice.",
        ),
      );
      const smax = sites[0][1];
      for (const [name, secs] of sites) {
        const item = el("div", "item");
        const line = el("div", "line");
        line.append(el("span", "name", name), el("span", "time", fmt(secs)));
        const bar = el("div", "bar");
        const fill = el("div");
        fill.style.width = `${Math.max(2, (secs / smax) * 100)}%`;
        bar.append(fill);
        item.append(line, bar);
        webs.append(item);
      }
    }
  }

  $("note").textContent = state.error || state.lastError || "";
}

async function refresh() {
  await chrome.runtime.sendMessage({ type: "tick" }).catch(() => {});
  await loadData();
  render();
}

// ---- views ------------------------------------------------------------------

function showLogin(msg, ok) {
  $("main").hidden = true;
  $("login").hidden = false;
  const m = $("loginMsg");
  m.hidden = !msg;
  m.textContent = msg || "";
  m.classList.toggle("ok", !!ok);
}

async function showMain() {
  $("login").hidden = true;
  $("main").hidden = false;
  await refresh();
}

async function loginAction(fn) {
  const email = $("email").value,
    password = $("password").value;
  try {
    showLogin("Please wait...", true);
    state.session = await fn(email, password);
    await chrome.storage.local.set({ skip: false });
    // upload everything this browser has tracked so far
    chrome.runtime.sendMessage({ type: "sync", full: true });
    await showMain();
  } catch (e) {
    showLogin(e.message || "Something went wrong.");
  }
}

$("signIn").onclick = () => loginAction(fb.signIn);
$("signUp").onclick = () => loginAction(fb.signUp);
$("password").addEventListener("keydown", (e) => {
  if (e.key === "Enter") loginAction(fb.signIn);
});
$("forgot").onclick = async (e) => {
  e.preventDefault();
  if (!$("email").value.trim()) return showLogin("Enter your email first.");
  try {
    await fb.resetPassword($("email").value);
    showLogin("Password reset email sent.", true);
  } catch (err) {
    showLogin(err.message);
  }
};
$("offline").onclick = async (e) => {
  e.preventDefault();
  await chrome.storage.local.set({ skip: true });
  state.offlineMode = true;
  await showMain();
};

$("range").onclick = (e) => {
  const d = Number(e.target.dataset?.d);
  if (!d) return;
  state.days = d;
  refresh();
};
$("syncBtn").onclick = async () => {
  $("note").textContent = "Syncing...";
  await chrome.runtime.sendMessage({ type: "sync", full: false });
  await refresh();
};
$("tabBtn").onclick = () =>
  chrome.tabs.create({ url: chrome.runtime.getURL("popup.html?tab=1") });
$("outBtn").onclick = async () => {
  if (state.session) {
    await fb.signOut();
    state.session = null;
  }
  await chrome.storage.local.set({ skip: false });
  showLogin();
};

// ---- start ------------------------------------------------------------------

(async () => {
  state.session = await fb.getSession();
  const { skip } = await chrome.storage.local.get("skip");
  if (fb.configured && !state.session && !skip) showLogin();
  else await showMain();
})();
