import { useEffect, useState } from "react";
import { api, type User } from "../api";
import { Field } from "../ui";

export function Login({ onDone }: { onDone: (u: User) => void }) {
  const [identifier, setIdentifier] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [release, setRelease] = useState<{ available: boolean; url?: string; version?: string } | null>(null);

  useEffect(() => { api.get<typeof release>("/releases/latest").then(setRelease).catch(() => {}); }, []);

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setBusy(true); setError(null);
    try { onDone(await api.login(identifier, password)); }
    catch (err) { setError((err as Error).message); }
    finally { setBusy(false); }
  };

  return (
    <div className="login">
      <section className="login-art" aria-hidden>
        <svg className="river" viewBox="0 0 600 800" preserveAspectRatio="xMidYMid slice">
          <path className="flow" d="M-20 620C90 540 150 660 250 560S380 420 470 470 600 380 640 330" stroke="#b5432a" strokeOpacity=".28" strokeWidth="92" />
          <path className="flow" d="M-20 620C90 540 150 660 250 560S380 420 470 470 600 380 640 330" stroke="#1f6f86" strokeWidth="14" />
          <path className="flow" d="M-20 620C90 540 150 660 250 560S380 420 470 470 600 380 640 330" stroke="#8fd14f" strokeWidth="2" strokeDasharray="2 14" />
        </svg>
        <div className="brand" style={{ padding: 0, position: "relative" }}><img src="./mark.svg" alt="" /><span>EcoGuard</span></div>
        <div style={{ position: "relative" }}>
          <h1>Every report, located and on record.</h1>
          <p style={{ marginTop: 14, maxWidth: "40ch", color: "#b9cdbf" }}>
            The red band is the protected 100 metres either side of River Rwizi. Reports that land inside it come to you first.
          </p>
        </div>
      </section>
      <section className="login-form">
        <form onSubmit={submit}>
          <div><h2>Sign in</h2><p className="muted">Officers and administrators use the same sign-in as the mobile app.</p></div>
          {error && <div className="banner bad" role="alert">{error}</div>}
          <Field label="Phone number or e-mail"><input className="input" value={identifier} onChange={(e) => setIdentifier(e.target.value)} autoComplete="username" required /></Field>
          <Field label="Password"><input className="input" type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" required /></Field>
          <button className="btn primary" disabled={busy}>{busy ? "Signing in" : "Sign in"}</button>
          {release?.available && release.url && <div className="card stack" style={{ marginTop: 8 }}>
            <b>EcoGuard mobile app</b>
            <span className="muted small">Download the Android release{release.version ? ` ${release.version}` : ""} that uses this API.</span>
            <a className="btn" href={release.url}>Download APK</a>
          </div>}
        </form>
      </section>
    </div>
  );
}
