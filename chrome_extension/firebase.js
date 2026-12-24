import { API_KEY, PROJECT_ID } from "./config.js";

const AUTH = "https://identitytoolkit.googleapis.com/v1/accounts";
const FS = `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}/databases/(default)/documents`;

export const configured =
  API_KEY !== "YOUR_WEB_API_KEY" && PROJECT_ID !== "YOUR_PROJECT_ID";

const FRIENDLY = {
  EMAIL_EXISTS: "An account with this email already exists. Sign in instead.",
  EMAIL_NOT_FOUND: "No account found with this email.",
  INVALID_PASSWORD: "Wrong password.",
  INVALID_LOGIN_CREDENTIALS: "Wrong email or password.",
  INVALID_EMAIL: "That email address looks invalid.",
  MISSING_EMAIL: "Enter your email.",
  MISSING_PASSWORD: "Enter your password.",
  WEAK_PASSWORD: "Password must be at least 6 characters.",
  USER_DISABLED: "This account has been disabled.",
  TOO_MANY_ATTEMPTS_TRY_LATER: "Too many attempts. Try again in a few minutes.",
  OPERATION_NOT_ALLOWED:
    "Email/password sign-in is not enabled in Firebase Authentication.",
  PERMISSION_DENIED:
    "Firestore rules are blocking access. Publish the rules from the README.",
  TOKEN_EXPIRED: "Session expired. Please sign in again.",
  INVALID_REFRESH_TOKEN: "Session expired. Please sign in again.",
  USER_NOT_FOUND: "Session expired. Please sign in again.",
};

export const dayKey = (d) => {
  const p = (n) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`;
};

async function request(url, options) {
  let res;
  try {
    res = await fetch(url, options);
  } catch {
    throw Object.assign(new Error("No internet connection"), {
      code: "NETWORK",
    });
  }
  let body = null;
  try {
    body = await res.json();
  } catch {
    /* ignore */
  }
  if (!res.ok) {
    const e = Array.isArray(body) ? body[0] : body;
    const raw = e?.error?.message || "";
    const first = raw.split(/[ :]/)[0];
    const status = e?.error?.status;
    const code = FRIENDLY[first]
      ? first
      : FRIENDLY[status]
        ? status
        : first || `HTTP_${res.status}`;
    throw Object.assign(
      new Error(FRIENDLY[code] || raw || `Request failed (${res.status})`),
      { code },
    );
  }
  return body;
}

const jsonPost = (token, body, method = "POST") => ({
  method,
  headers: {
    "Content-Type": "application/json",
    ...(token ? { Authorization: `Bearer ${token}` } : {}),
  },
  body: JSON.stringify(body),
});

function encodeValue(v) {
  if (v === null || v === undefined) return { nullValue: null };
  if (typeof v === "string") return { stringValue: v };
  if (typeof v === "boolean") return { booleanValue: v };
  if (typeof v === "number")
    return Number.isInteger(v)
      ? { integerValue: String(v) }
      : { doubleValue: v };
  if (v instanceof Date) return { timestampValue: v.toISOString() };
  return { mapValue: { fields: encodeFields(v) } };
}
const encodeFields = (o) =>
  Object.fromEntries(Object.entries(o).map(([k, v]) => [k, encodeValue(v)]));

function decodeValue(v) {
  if ("stringValue" in v) return v.stringValue;
  if ("integerValue" in v) return Number(v.integerValue);
  if ("doubleValue" in v) return v.doubleValue;
  if ("booleanValue" in v) return v.booleanValue;
  if ("timestampValue" in v) return v.timestampValue;
  if ("mapValue" in v) return decodeFields(v.mapValue.fields || {});
  return null;
}
const decodeFields = (f) =>
  Object.fromEntries(Object.entries(f).map(([k, v]) => [k, decodeValue(v)]));

export async function getSession() {
  const { session } = await chrome.storage.local.get("session");
  return session || null;
}
const saveSession = (session) => chrome.storage.local.set({ session });
export const signOut = () => chrome.storage.local.remove("session");

async function authCall(method, email, password) {
  const j = await request(
    `${AUTH}:${method}?key=${API_KEY}`,
    jsonPost(null, { email: email.trim(), password, returnSecureToken: true }),
  );
  const s = {
    uid: j.localId,
    email: j.email || email,
    idToken: j.idToken,
    refreshToken: j.refreshToken,
    expiresAt: Date.now() + Number(j.expiresIn) * 1000,
  };
  await saveSession(s);
  return s;
}
export const signIn = (email, password) =>
  authCall("signInWithPassword", email, password);
export const signUp = (email, password) => authCall("signUp", email, password);
export const resetPassword = (email) =>
  request(
    `${AUTH}:sendOobCode?key=${API_KEY}`,
    jsonPost(null, { requestType: "PASSWORD_RESET", email: email.trim() }),
  );

async function validSession() {
  let s = await getSession();
  if (!s) return null;
  if (Date.now() > s.expiresAt - 120000) {
    try {
      const j = await request(
        `https://securetoken.googleapis.com/v1/token?key=${API_KEY}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/x-www-form-urlencoded" },
          body: new URLSearchParams({
            grant_type: "refresh_token",
            refresh_token: s.refreshToken,
          }),
        },
      );
      s = {
        ...s,
        uid: j.user_id,
        idToken: j.id_token,
        refreshToken: j.refresh_token,
        expiresAt: Date.now() + Number(j.expires_in) * 1000,
      };
      await saveSession(s);
    } catch (e) {
      if (e.code !== "NETWORK") await signOut();
      throw e;
    }
  }
  return s;
}

export async function getDevice() {
  const { device } = await chrome.storage.local.get("device");
  if (device) return device;
  const id = Array.from(crypto.getRandomValues(new Uint8Array(6)), (b) =>
    b.toString(16).padStart(2, "0"),
  ).join("");
  const d = { id, type: "chrome", name: "Chrome browser" };
  await chrome.storage.local.set({ device: d });
  return d;
}

export async function pushDay(day, apps) {
  const s = await validSession();
  if (!s) return;
  const d = await getDevice();
  const fields = {
    day,
    deviceId: d.id,
    deviceName: d.name,
    deviceType: d.type,
    updatedAt: new Date(),
    apps,
  };
  await request(
    `${FS}/users/${s.uid}/days/${day}_${d.id}`,
    jsonPost(s.idToken, { fields: encodeFields(fields) }, "PATCH"),
  );
}

/** All devices' usage between two yyyy-MM-dd days, as flat entries. */
export async function queryRange(from, to) {
  const s = await validSession();
  if (!s) return [];
  const f = (op, v) => ({
    fieldFilter: { field: { fieldPath: "day" }, op, value: { stringValue: v } },
  });
  const body = {
    structuredQuery: {
      from: [{ collectionId: "days" }],
      where: {
        compositeFilter: {
          op: "AND",
          filters: [
            f("GREATER_THAN_OR_EQUAL", from),
            f("LESS_THAN_OR_EQUAL", to),
          ],
        },
      },
    },
  };
  const res = await request(
    `${FS}/users/${s.uid}:runQuery`,
    jsonPost(s.idToken, body),
  );
  const out = [];
  for (const item of res || []) {
    if (!item.document) continue;
    const doc = decodeFields(item.document.fields || {});
    for (const [app, secs] of Object.entries(doc.apps || {})) {
      out.push({
        day: doc.day,
        deviceId: doc.deviceId,
        deviceType: doc.deviceType,
        deviceName: doc.deviceName,
        app,
        seconds: Number(secs),
      });
    }
  }
  return out;
}
