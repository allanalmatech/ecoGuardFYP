// Thin API client. One place for the base URL, the token and error text.
const BASE = (import.meta.env.VITE_API_URL ?? "http://localhost:8000") + "/api/v1";
const KEY = "ecoguard.session";

export type User = { id: string; name: string; email: string | null; phone: string | null; role: string;
  role_label: string; organisation: string | null; is_active: boolean; permissions: string[];
  created_at: string; last_login_at: string | null };
type Session = { access_token: string; refresh_token: string; user: User };

let session: Session | null = JSON.parse(localStorage.getItem(KEY) ?? "null");
let onExpire: () => void = () => {};

export const getSession = () => session;
export const setExpireHandler = (fn: () => void) => { onExpire = fn; };
export function saveSession(s: Session | null) {
  session = s;
  if (s) localStorage.setItem(KEY, JSON.stringify(s)); else localStorage.removeItem(KEY);
}

export class ApiError extends Error {
  constructor(public status: number, message: string) { super(message); }
}

async function refresh(): Promise<boolean> {
  if (!session) return false;
  const r = await fetch(BASE + "/auth/refresh", { method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ refresh_token: session.refresh_token }) });
  if (!r.ok) return false;
  saveSession({ ...session, ...(await r.json()) });
  return true;
}

async function raw(path: string, init: RequestInit = {}, retry = true): Promise<Response> {
  const headers = new Headers(init.headers);
  if (session) headers.set("Authorization", "Bearer " + session.access_token);
  if (init.body && !(init.body instanceof FormData)) headers.set("Content-Type", "application/json");
  let r: Response;
  try { r = await fetch(BASE + path, { ...init, headers }); }
  catch { throw new ApiError(0, "Cannot reach the server. Check your connection."); }
  if (r.status === 401 && retry && session && (await refresh())) return raw(path, init, false);
  if (r.status === 401 && session) { saveSession(null); onExpire(); }
  if (!r.ok) {
    const body = await r.json().catch(() => ({}));
    const detail = typeof body.detail === "string" ? body.detail : "Something went wrong. Try again.";
    throw new ApiError(r.status, detail);
  }
  return r;
}

export const api = {
  get: async <T = any>(path: string): Promise<T> => (await raw(path)).json(),
  send: async <T = any>(method: string, path: string, body?: unknown): Promise<T> => {
    const r = await raw(path, { method, body: body instanceof FormData ? body : body === undefined ? undefined : JSON.stringify(body) });
    return r.status === 204 ? (undefined as T) : r.json();
  },
  blob: async (path: string): Promise<Blob> => (await raw(path.replace("/api/v1", ""))).blob(),
  login: async (identifier: string, password: string) => {
    const s = await api.send<Session>("POST", "/auth/login", { identifier, password });
    saveSession(s);
    return s.user;
  },
};

export const can = (permission: string) => !!session?.user.permissions.includes(permission);
