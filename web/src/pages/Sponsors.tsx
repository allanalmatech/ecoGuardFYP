import { useState } from "react";
import { Plus } from "lucide-react";
import { api } from "../api";
import { ugx } from "../domain";
import { Dialog, Empty, Field, PageHead, useAction, useLoad } from "../ui";

const BLANK = { sponsor: "", title: "", body: "", cta_label: "", cta_url: "", placement: "home", fee_ugx: 0, active: true, ends_at: "" };
const PLACE: Record<string, string> = { home: "Home screen", wallet: "Wallet", inbox: "Inbox" };

export function Sponsors() {
  const list = useLoad<{ ads: any[]; revenue_ugx: number }>("/admin/ads");
  const [edit, setEdit] = useState<any | null>(null);
  const { busy, run } = useAction();
  const save = () => run(async () => {
    const body = { ...edit, fee_ugx: Number(edit.fee_ugx) || 0, ends_at: edit.ends_at ? new Date(edit.ends_at).toISOString() : null, starts_at: null };
    await (edit.id ? api.send("PUT", `/admin/ads/${edit.id}`, body) : api.send("POST", "/admin/ads", body));
    setEdit(null); list.reload();
  }, "Sponsored message saved");
  const set = (k: string) => (e: any) => setEdit({ ...edit, [k]: e.target.type === "checkbox" ? e.target.checked : e.target.value });
  return (
    <>
      <PageHead title="Sponsors" sub="Sponsored messages appear as one clearly labelled card in the app. They never interrupt reporting.">
        <span className="tag ok" style={{ fontSize: 14, padding: "6px 12px" }}>Booked: {ugx(list.data?.revenue_ugx ?? 0)}</span>
        <button className="btn primary" onClick={() => setEdit({ ...BLANK })}><Plus size={17} /> New sponsored message</button>
      </PageHead>
      <div className="card flush">
        <table><thead><tr><th>Sponsor</th><th>Message</th><th>Where</th><th>Seen</th><th>Tapped</th><th>Fee</th><th>Status</th><th></th></tr></thead><tbody>
          {list.data?.ads.map((a) => (
            <tr key={a.id}><td><b>{a.sponsor}</b></td><td>{a.title}</td><td>{PLACE[a.placement]}</td><td className="num">{a.impressions}</td>
              <td className="num">{a.clicks}{a.impressions > 0 && <span className="muted small"> ({Math.round((a.clicks / a.impressions) * 100)}%)</span>}</td>
              <td className="num">{ugx(a.fee_ugx)}</td><td>{a.active ? <span className="tag ok">Running</span> : <span className="tag">Paused</span>}</td>
              <td><button className="btn sm" onClick={() => setEdit({ ...a, ends_at: a.ends_at?.slice(0, 10) ?? "" })}>Edit</button></td></tr>
          ))}
        </tbody></table>
        {list.data?.ads.length === 0 && <Empty title="No sponsors yet">Add a sponsored message to start earning.</Empty>}
      </div>
      {edit && (
        <Dialog title={edit.id ? "Edit sponsored message" : "New sponsored message"} onClose={() => setEdit(null)}>
          <div className="grid g2"><Field label="Sponsor"><input className="input" value={edit.sponsor} onChange={set("sponsor")} /></Field>
            <Field label="Fee in UGX"><input className="input" inputMode="numeric" value={edit.fee_ugx} onChange={set("fee_ugx")} /></Field></div>
          <Field label="Headline"><input className="input" value={edit.title} onChange={set("title")} /></Field>
          <Field label="Text"><textarea className="input" value={edit.body} onChange={set("body")} maxLength={400} /></Field>
          <div className="grid g2"><Field label="Button label"><input className="input" value={edit.cta_label} onChange={set("cta_label")} /></Field>
            <Field label="Link"><input className="input" value={edit.cta_url} onChange={set("cta_url")} placeholder="https://" /></Field></div>
          <div className="grid g2"><Field label="Where it shows"><select className="input" value={edit.placement} onChange={set("placement")}>{Object.entries(PLACE).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
            <Field label="Ends on (optional)"><input className="input" type="date" value={edit.ends_at} onChange={set("ends_at")} /></Field></div>
          <label className="row"><input type="checkbox" checked={edit.active} onChange={set("active")} /> Running</label>
          <div className="row" style={{ justifyContent: "flex-end" }}><button className="btn" onClick={() => setEdit(null)}>Cancel</button>
            <button className="btn primary" disabled={busy || edit.sponsor.length < 2 || edit.title.length < 2} onClick={save}>Save</button></div>
        </Dialog>
      )}
    </>
  );
}
