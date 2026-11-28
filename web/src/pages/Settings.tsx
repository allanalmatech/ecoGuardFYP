import { useEffect, useState } from "react";
import { api } from "../api";
import { RiverMap } from "../components/RiverMap";
import { fmtDate } from "../domain";
import { Field, PageHead, useAction, useLoad } from "../ui";

export function Settings() {
  const boundary = useLoad<any>("/admin/boundary");
  const settings = useLoad<any>("/admin/settings");
  const deployment = useLoad<any>("/admin/deployment");
  const [text, setText] = useState("");
  const [meta, setMeta] = useState({ buffer_m: 100, half_width_m: 10, source: "", validated: false });
  const [thresholds, setThresholds] = useState({ review: 0.5, auto_pass: 0.8 });
  const [rules, setRules] = useState<Record<string, number>>({});
  const [aiForm, setAiForm] = useState({ provider: "anthropic", model: "claude-haiku-5-5", apiKey: "", clearApiKey: false });
  const { busy, run } = useAction();
  const updateAction = useAction();

  useEffect(() => {
    const b = boundary.data?.boundary;
    if (b) { setText(b.points.map((p: number[]) => `${p[0]}, ${p[1]}`).join("\n")); setMeta({ buffer_m: b.buffer_m, half_width_m: b.half_width_m, source: b.source, validated: b.validated }); }
  }, [boundary.data]);
  useEffect(() => {
    if (settings.data) {
      setThresholds(settings.data.thresholds);
      setRules(settings.data.points_rules);
      setAiForm((current) => ({ ...current, provider: settings.data.ai?.provider ?? current.provider, model: settings.data.ai?.model ?? current.model }));
    }
  }, [settings.data]);
  useEffect(() => {
    if (deployment.data?.status !== "running") return;
    const timer = window.setInterval(() => deployment.reload(), 3000);
    return () => window.clearInterval(timer);
  }, [deployment.data?.status]);

  const saveBoundary = () => run(async () => { boundary.setData(await api.send("PUT", "/admin/boundary", { points_text: text, ...meta, buffer_m: Number(meta.buffer_m), half_width_m: Number(meta.half_width_m) })); }, "River boundary saved. New reports use it straight away.");
  const loadGeoJson = async (file?: File) => {
    if (!file) return;
    run(async () => { boundary.setData(await api.send("PUT", "/admin/boundary", { geojson: JSON.parse(await file.text()), ...meta })); }, "Boundary imported from GeoJSON.");
  };
  const saveRules = () => run(async () => {
    settings.setData(await api.send("PUT", "/admin/settings", {
      thresholds, points_rules: rules,
      ai: { provider: aiForm.provider, model: aiForm.model, api_key: aiForm.apiKey || undefined, clear_api_key: aiForm.clearApiKey },
    }));
    setAiForm((current) => ({ ...current, apiKey: "", clearApiKey: false }));
  }, "AI and points settings saved");
  const startUpdate = () => updateAction.run(async () => { deployment.setData(await api.send("POST", "/admin/deployment/update")); }, "Server update started");
  const b = boundary.data?.boundary;
  const ai = settings.data?.ai;
  const RULE_WORDS: Record<string, string> = { report_received: "Report received", report_accepted: "Accepted by an officer", report_verified: "Confirmed on site", report_resolved: "Case resolved" };

  return (
    <>
      <PageHead title="Settings" />
      <div className="grid g2" style={{ alignItems: "start" }}>
        <div className="card stack">
          <h2>River boundary</h2>
          <p className="muted">Trace the river in Google Maps: right-click a point on the water, click the coordinates to copy them, and paste one point per line, following the river from one end to the other. The red band on the map is the protected zone.</p>
          <RiverMap pins={[]} boundary={b ?? null} height={280} />
          <Field label="River points (latitude, longitude)"><textarea className="input num" style={{ minHeight: 150, fontSize: 13 }} value={text} onChange={(e) => setText(e.target.value)} spellCheck={false} /></Field>
          <div className="grid g2">
            <Field label="Buffer width in metres" hint="The legal distance from the highest water mark."><input className="input" type="number" value={meta.buffer_m} onChange={(e) => setMeta({ ...meta, buffer_m: Number(e.target.value) })} /></Field>
            <Field label="Line to water mark in metres" hint="Half the river's width at high water, since the line runs mid-river."><input className="input" type="number" value={meta.half_width_m} onChange={(e) => setMeta({ ...meta, half_width_m: Number(e.target.value) })} /></Field>
          </div>
          <Field label="Source"><input className="input" value={meta.source} onChange={(e) => setMeta({ ...meta, source: e.target.value })} placeholder="For example: Google Maps trace, 14 Nov 2026" /></Field>
          <label className="row"><input type="checkbox" checked={meta.validated} onChange={(e) => setMeta({ ...meta, validated: e.target.checked })} /> City environment officers have checked this line</label>
          <div className="row wrap"><button className="btn primary" disabled={busy} onClick={saveBoundary}>Save boundary</button>
            <label className="btn">Import GeoJSON<input type="file" accept=".json,.geojson" className="sr" onChange={(e) => loadGeoJson(e.target.files?.[0])} /></label>
            {b && <span className="muted small">Last changed {fmtDate(b.updated_at)}</span>}</div>
        </div>
        <div className="stack">
          <div className="card stack">
            <h2>AI screening</h2>
            {ai && <div className={"banner" + (ai.configured ? "" : " bad")}>{ai.configured ? `Connected to ${ai.provider}, model ${ai.model}.` : "No AI key is set on the server, so every report goes to human review."}</div>}
            <div className="grid g2">
              <Field label="Provider"><select className="input" value={aiForm.provider} onChange={(e) => setAiForm({ ...aiForm, provider: e.target.value })}><option value="anthropic">Anthropic</option></select></Field>
              <Field label="Model"><input className="input" value={aiForm.model} onChange={(e) => setAiForm({ ...aiForm, model: e.target.value })} /></Field>
            </div>
            <Field label="API key" hint="Leave blank to keep the saved key. It is encrypted in the database and never shown again."><input className="input" type="password" value={aiForm.apiKey} onChange={(e) => setAiForm({ ...aiForm, apiKey: e.target.value, clearApiKey: false })} autoComplete="new-password" placeholder={ai?.configured ? "Saved key unchanged" : "Paste provider API key"} /></Field>
            <label className="row"><input type="checkbox" checked={aiForm.clearApiKey} onChange={(e) => setAiForm({ ...aiForm, clearApiKey: e.target.checked, apiKey: "" })} /> Remove the saved API key</label>
            <Field label={`Send to human review below ${Math.round(thresholds.review * 100)}%`}><input type="range" min={0.1} max={0.9} step={0.05} value={thresholds.review} onChange={(e) => setThresholds({ ...thresholds, review: Math.min(Number(e.target.value), thresholds.auto_pass - 0.05) })} /></Field>
            <Field label={`Mark "AI confident" from ${Math.round(thresholds.auto_pass * 100)}%`}><input type="range" min={0.2} max={1} step={0.05} value={thresholds.auto_pass} onChange={(e) => setThresholds({ ...thresholds, auto_pass: Math.max(Number(e.target.value), thresholds.review + 0.05) })} /></Field>
            <p className="muted small">The AI only sorts the queue. An officer accepts or rejects every report.</p>
          </div>
          <div className="card stack">
            <h2>Connections</h2>
            <p className="muted small">Set on the server in the .env file. See DEPLOYMENT.md.</p>
            {[["push", "Push notifications (Firebase)", "Messages still reach the app's inbox when it syncs."],
              ["sms", "Verification codes by SMS", "People who sign up with a phone number cannot verify it."],
              ["email", "Verification codes by e-mail", "People who sign up with an e-mail cannot verify it."]].map(([key, label, off]) => {
              const on = settings.data?.integrations?.[key];
              return <div key={key} className="row between"><span><b>{label}</b>{!on && <><br /><span className="muted small">{off}</span></>}</span>
                <span className={"tag " + (on ? "ok" : "warn")}>{on ? "Connected" : "Not set up"}</span></div>;
            })}
          </div>
          <div className="card stack">
            <h2>Server release</h2>
            <p className="muted small">Pull the approved Git branch, rebuild the portal, restart the API, and publish a new APK when the server has Flutter installed.</p>
            {deployment.data?.message && <div className={"banner" + (deployment.data.status === "failed" ? " bad" : "")}>{deployment.data.message}</div>}
            <div className="row between"><span className="muted small">Status: {deployment.data?.status ?? "checking"}</span>
              <button className="btn primary" disabled={updateAction.busy || deployment.data?.status === "running"} onClick={startUpdate}>
                {deployment.data?.status === "running" ? "Updating" : "Update from Git"}
              </button>
            </div>
          </div>
          <div className="card stack">
            <h2>Points</h2>
            <div className="grid g2">{Object.keys(RULE_WORDS).map((k) => (
              <Field key={k} label={RULE_WORDS[k]}><input className="input" type="number" min={0} value={rules[k] ?? 0} onChange={(e) => setRules({ ...rules, [k]: Number(e.target.value) })} /></Field>
            ))}</div>
             <button className="btn primary" disabled={busy} onClick={saveRules} style={{ justifySelf: "start" }}>Save AI and points settings</button>
          </div>
        </div>
      </div>
    </>
  );
}
