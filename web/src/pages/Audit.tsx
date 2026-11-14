import { useState } from "react";
import { Download, ShieldCheck, Trash2 } from "lucide-react";
import { api, can } from "../api";
import { fmtDate } from "../domain";
import { Dialog, Field, PageHead, useAction, useLoad, useToast } from "../ui";

const GROUPS = [["", "Everything"], ["auth", "Sign-ins"], ["report", "Reports"], ["case", "Case work"], ["user", "People"], ["reward", "Rewards"], ["message", "Messages"], ["ad", "Sponsors"], ["audit", "Audit actions"], ["settings", "Settings"], ["boundary", "River boundary"]];
const PAGE = 50;

export function Audit() {
  const [action, setAction] = useState("");
  const [page, setPage] = useState(0);
  const { data, reload } = useLoad<any>(`/admin/audit?limit=${PAGE}&offset=${page * PAGE}${action ? `&action=${action}` : ""}`);
  const [purge, setPurge] = useState(false);
  const [days, setDays] = useState(365);
  const [typed, setTyped] = useState("");
  const { busy, run } = useAction();
  const toast = useToast();

  const exportCsv = () => run(async () => {
    const blob = await api.blob(`/admin/audit/export${action ? `?action=${action}` : ""}`);
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob); a.download = "ecoguard-audit.csv"; a.click();
  });
  const verify = () => run(async () => {
    const r = await api.get("/admin/audit/verify");
    toast(r.intact ? `All ${r.rows} entries are intact.` : `Warning: ${r.broken_ids.length} entries were altered.`, !r.intact);
  });
  const pages = Math.ceil((data?.total ?? 0) / PAGE);

  return (
    <>
      <PageHead title="Audit trail" sub="Every sign-in and every change, by whom and when. Entries are chained, so an edited entry shows up when you check.">
        <button className="btn" onClick={verify} disabled={busy}><ShieldCheck size={17} /> Check integrity</button>
        <button className="btn" onClick={exportCsv} disabled={busy}><Download size={17} /> Export CSV</button>
        {can("audit.purge") && <button className="btn danger" onClick={() => { setPurge(true); setTyped(""); }}><Trash2 size={17} /> Delete old logs</button>}
      </PageHead>
      <div className="row wrap" style={{ marginBottom: 14 }}>
        <select className="input" style={{ maxWidth: 240 }} value={action} onChange={(e) => { setAction(e.target.value); setPage(0); }} aria-label="Filter by kind of action">
          {GROUPS.map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select>
        <span className="muted small">{data?.total ?? 0} entries{data?.oldest && `, oldest from ${fmtDate(data.oldest)}`}</span>
      </div>
      <div className="card flush">
        <table><thead><tr><th>When</th><th>Who</th><th>Action</th><th>Details</th><th>From</th></tr></thead><tbody>
          {data?.logs.map((l: any) => (
            <tr key={l.id}><td className="small" style={{ whiteSpace: "nowrap" }}>{fmtDate(l.at)}</td><td><b>{l.actor}</b><br /><span className="muted small">{l.role}</span></td>
              <td><span className="tag">{l.action}</span></td>
              <td className="small muted" style={{ maxWidth: 380, wordBreak: "break-word" }}>{Object.entries(l.detail).map(([k, v]) => `${k}: ${JSON.stringify(v)}`).join(", ")}</td>
              <td className="small num">{l.ip}</td></tr>
          ))}
        </tbody></table>
      </div>
      {pages > 1 && <div className="row" style={{ justifyContent: "center", marginTop: 14 }}>
        <button className="btn sm" disabled={page === 0} onClick={() => setPage(page - 1)}>Newer</button><span className="small muted">Page {page + 1} of {pages}</span>
        <button className="btn sm" disabled={page >= pages - 1} onClick={() => setPage(page + 1)}>Older</button></div>}
      {purge && (
        <Dialog title="Delete old logs" onClose={() => setPurge(false)}>
          <div className="banner bad">This cannot be undone. Export a CSV first if you may need these entries, for example for a court case.</div>
          <Field label="Delete entries older than"><select className="input" value={days} onChange={(e) => setDays(Number(e.target.value))}>
            <option value={90}>90 days</option><option value={180}>6 months</option><option value={365}>1 year</option><option value={730}>2 years</option></select></Field>
          <Field label='Type "delete" to confirm'><input className="input" value={typed} onChange={(e) => setTyped(e.target.value)} /></Field>
          <p className="muted small">Entries from the last 30 days can never be deleted. The deletion itself is recorded in the trail.</p>
          <div className="row" style={{ justifyContent: "flex-end" }}><button className="btn" onClick={() => setPurge(false)}>Cancel</button>
            <button className="btn danger" disabled={busy || typed.trim().toLowerCase() !== "delete"} onClick={async () => {
              let n = 0;
              if (await run(async () => { n = (await api.send("POST", "/admin/audit/purge", { older_than_days: days })).deleted; })) { toast(`Deleted ${n} old entries.`); setPurge(false); reload(); }
            }}>Delete old logs</button></div>
        </Dialog>
      )}
    </>
  );
}
