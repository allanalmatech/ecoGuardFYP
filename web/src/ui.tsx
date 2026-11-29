// Small shared building blocks. Kept in one file so the vocabulary stays consistent.
import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from "react";
import { X } from "lucide-react";
import { api, ApiError } from "./api";
import { cat } from "./domain";

type ToastFn = (text: string, bad?: boolean) => void;
const ToastCtx = createContext<ToastFn>(() => {});
export const useToast = () => useContext(ToastCtx);

export function ToastHost({ children }: { children: ReactNode }) {
  const [toast, setToast] = useState<{ text: string; bad: boolean } | null>(null);
  const show = useCallback<ToastFn>((text, bad = false) => {
    setToast({ text, bad });
    window.setTimeout(() => setToast(null), 3600);
  }, []);
  return (
    <ToastCtx.Provider value={show}>
      {children}
      <div aria-live="polite">{toast && <div className={"toast" + (toast.bad ? " bad" : "")} role="status">{toast.text}</div>}</div>
    </ToastCtx.Provider>
  );
}

/** Loads data, exposes loading/error state and a reload function. */
export function useLoad<T>(path: string | null, deps: unknown[] = []) {
  const [data, setData] = useState<T | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [tick, setTick] = useState(0);
  useEffect(() => {
    if (!path) { setData(null); return; }
    let live = true;
    setError(null);
    api.get<T>(path).then((d) => live && setData(d)).catch((e: ApiError) => live && setError(e.message));
    return () => { live = false; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [path, tick, ...deps]);
  return { data, error, loading: !data && !error, reload: () => setTick((t) => t + 1), setData };
}

/** Runs an action with a busy flag and reports the outcome as a toast. */
export function useAction() {
  const toast = useToast();
  const [busy, setBusy] = useState(false);
  const run = async (fn: () => Promise<unknown>, done?: string) => {
    setBusy(true);
    try { await fn(); if (done) toast(done); return true; }
    catch (e) { toast((e as Error).message, true); return false; }
    finally { setBusy(false); }
  };
  return { busy, run };
}

export function Dialog({ title, onClose, children, wide }: { title: string; onClose: () => void; children: ReactNode; wide?: boolean }) {
  const ref = useRef<HTMLDivElement>(null);
  const closeRef = useRef(onClose);
  closeRef.current = onClose;
  useEffect(() => {
    const previous = document.activeElement as HTMLElement | null;
    const field = ref.current?.querySelector<HTMLElement>("input, textarea, select");
    (field ?? ref.current?.querySelector<HTMLElement>("button"))?.focus();
    const onKey = (e: KeyboardEvent) => e.key === "Escape" && closeRef.current();
    window.addEventListener("keydown", onKey);
    return () => { window.removeEventListener("keydown", onKey); previous?.focus(); };
  }, []);
  return (
    <div className="scrim" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div className={"dialog" + (wide ? " wide" : "")} role="dialog" aria-modal="true" aria-label={title} ref={ref}>
        <div className="row between"><h2>{title}</h2>
          <button className="btn ghost sm" onClick={onClose} aria-label="Close"><X size={18} /></button></div>
        {children}
      </div>
    </div>
  );
}

export function Field({ label, children, hint }: { label: string; children: ReactNode; hint?: string }) {
  return <label className="field">{label}{children}{hint && <span className="muted small" style={{ fontWeight: 400 }}>{hint}</span>}</label>;
}

export function CategoryBadge({ value, size = 30 }: { value?: string | null; size?: number }) {
  const c = cat(value);
  return <span className="cat-dot" style={{ background: c.tone, width: size, height: size }} title={c.label} aria-hidden><c.icon size={size * 0.55} /></span>;
}

export const confidenceWord = (v: number) => (v >= 0.8 ? "High" : v >= 0.5 ? "Medium" : "Low");

export function Confidence({ value, thresholds = [0.5, 0.8] }: { value: number | null; thresholds?: number[] }) {
  if (value === null) return <span className="muted small">No AI score</span>;
  const tone = value >= thresholds[1] ? "var(--shoot)" : value >= thresholds[0] ? "var(--sun)" : "var(--laterite)";
  return (
    <div className="meter" role="meter" aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round(value * 100)}
      aria-label={`AI confidence ${Math.round(value * 100)} percent, ${confidenceWord(value)}`}>
      <i style={{ width: `${value * 100}%`, background: tone }} />
      {thresholds.map((t) => <s key={t} style={{ left: `${t * 100}%` }} />)}
    </div>
  );
}

/** Evidence images are private, so they are fetched with the token and shown from memory. */
export function AuthImage({ src, alt, className, onClick }: { src: string | null; alt: string; className?: string; onClick?: () => void }) {
  const [url, setUrl] = useState<string | null>(null);
  useEffect(() => {
    if (!src) return;
    let made: string | null = null, live = true;
    api.blob(src).then((b) => { if (live) { made = URL.createObjectURL(b); setUrl(made); } }).catch(() => {});
    return () => { live = false; if (made) URL.revokeObjectURL(made); setUrl(null); };
  }, [src]);
  return url ? <img src={url} alt={alt} className={className} onClick={onClick} loading="lazy" /> : <div className={(className ?? "") + " skeleton"} role="img" aria-label={alt} />;
}

export function Empty({ title, children }: { title: string; children?: ReactNode }) {
  return <div className="empty"><h3>{title}</h3>{children && <p style={{ marginTop: 6 }}>{children}</p>}</div>;
}

export function PageHead({ title, sub, children }: { title: string; sub?: string; children?: ReactNode }) {
  return <header className="page-head"><div><h1>{title}</h1>{sub && <p>{sub}</p>}</div><div className="row wrap">{children}</div></header>;
}
