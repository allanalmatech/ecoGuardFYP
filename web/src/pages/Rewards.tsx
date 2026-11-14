import { useState } from "react";
import { Plus, Check, X } from "lucide-react";
import { api } from "../api";
import { fmtDate } from "../domain";
import { Dialog, Empty, Field, PageHead, useAction, useLoad } from "../ui";

const BLANK = { title: "", description: "", kind: "voucher", partner: "", cost_points: 100, stock: 10, active: true };
const KIND: Record<string, string> = { voucher: "Shopping voucher", green_tech: "Green technology" };

export function Rewards() {
  const { data, reload } = useLoad<any>("/admin/rewards");
  const [edit, setEdit] = useState<any | null>(null);
  const { busy, run } = useAction();
  const set = (k: string) => (e: any) => setEdit({ ...edit, [k]: e.target.type === "checkbox" ? e.target.checked : e.target.value });
  const save = () => run(async () => {
    const body = { ...edit, cost_points: Number(edit.cost_points), stock: Number(edit.stock) };
    await (edit.id ? api.send("PUT", `/admin/rewards/${edit.id}`, body) : api.send("POST", "/admin/rewards", body));
    setEdit(null); reload();
  }, "Reward saved");
  const decide = (id: string, approve: boolean) => run(async () => { await api.send("POST", `/admin/redemptions/${id}/decide`, { approve }); reload(); }, approve ? "Approved. The reporter has their code." : "Rejected. Points refunded.");
  const pending = data?.redemptions.filter((r: any) => r.status === "pending") ?? [];
  const rules = data?.points_rules ?? {};
  return (
    <>
      <PageHead title="Rewards" sub="Reporters earn points as their reports move forward, then swap them for vouchers or green technology.">
        <button className="btn primary" onClick={() => setEdit({ ...BLANK })}><Plus size={17} /> Add reward</button>
      </PageHead>
      <div className="grid g4" style={{ marginBottom: 16 }}>
        {[["report_received", "Report received"], ["report_accepted", "Accepted by an officer"], ["report_verified", "Confirmed on site"], ["report_resolved", "Case resolved"]].map(([k, label]) => (
          <div className="card stat" key={k}><span className="num" style={{ color: "var(--green)" }}>+{rules[k] ?? 0}</span><span className="muted small">{label}</span></div>
        ))}
      </div>
      <div className="grid g2" style={{ alignItems: "start" }}>
        <div className="card flush">
          <div className="card-head"><h3>Requests waiting</h3><span className="tag warn">{pending.length}</span></div>
          {pending.length === 0 && <Empty title="All caught up">No reward requests are waiting.</Empty>}
          {pending.map((r: any) => (
            <div key={r.id} className="row" style={{ padding: "12px 18px", borderBottom: "1px solid #e3e9e0" }}>
              <div className="grow"><b>{r.reward_title}</b><br /><span className="muted small">{r.user_name}, {r.points} points, {fmtDate(r.at)}</span></div>
              <button className="btn sm primary" disabled={busy} onClick={() => decide(r.id, true)}><Check size={15} /> Approve</button>
              <button className="btn sm" disabled={busy} onClick={() => decide(r.id, false)}><X size={15} /> Reject</button>
            </div>
          ))}
          <div className="card-head" style={{ borderTop: "1px solid var(--line)" }}><h3>Decided</h3></div>
          <table><tbody>{data?.redemptions.filter((r: any) => r.status !== "pending").slice(0, 12).map((r: any) => (
            <tr key={r.id}><td>{r.reward_title}<br /><span className="muted small">{r.user_name}</span></td><td>{r.status === "approved" ? <span className="tag ok">Approved</span> : <span className="tag">Rejected</span>}</td><td className="num small">{r.code}</td></tr>
          ))}</tbody></table>
        </div>
        <div className="card flush">
          <div className="card-head"><h3>Catalogue</h3><span className="muted small">{data?.points_issued ?? 0} points issued so far</span></div>
          <table><thead><tr><th>Reward</th><th>Points</th><th>Stock</th><th></th></tr></thead><tbody>
            {data?.rewards.map((r: any) => (
              <tr key={r.id} style={{ opacity: r.active ? 1 : 0.55 }}><td><b>{r.title}</b><br /><span className="muted small">{KIND[r.kind]}{r.partner && `, ${r.partner}`}</span></td>
                <td className="num">{r.cost_points}</td><td className="num">{r.stock}</td><td><button className="btn sm" onClick={() => setEdit({ ...r })}>Edit</button></td></tr>
            ))}
          </tbody></table>
        </div>
      </div>
      {edit && (
        <Dialog title={edit.id ? "Edit reward" : "Add reward"} onClose={() => setEdit(null)}>
          <Field label="Name"><input className="input" value={edit.title} onChange={set("title")} /></Field>
          <Field label="Description"><textarea className="input" value={edit.description} onChange={set("description")} /></Field>
          <div className="grid g2"><Field label="Type"><select className="input" value={edit.kind} onChange={set("kind")}>{Object.entries(KIND).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
            <Field label="Partner"><input className="input" value={edit.partner} onChange={set("partner")} /></Field></div>
          <div className="grid g2"><Field label="Cost in points"><input className="input" type="number" min={1} value={edit.cost_points} onChange={set("cost_points")} /></Field>
            <Field label="In stock"><input className="input" type="number" min={0} value={edit.stock} onChange={set("stock")} /></Field></div>
          <label className="row"><input type="checkbox" checked={edit.active} onChange={set("active")} /> Offered in the app</label>
          <div className="row" style={{ justifyContent: "flex-end" }}><button className="btn" onClick={() => setEdit(null)}>Cancel</button><button className="btn primary" disabled={busy || edit.title.length < 2} onClick={save}>Save</button></div>
        </Dialog>
      )}
    </>
  );
}
