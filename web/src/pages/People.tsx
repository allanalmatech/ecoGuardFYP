import { useState } from "react";
import { UserPlus } from "lucide-react";
import { api, getSession } from "../api";
import { fmtDate } from "../domain";
import { Dialog, Field, PageHead, useAction, useLoad } from "../ui";

const PERMISSION_WORDS: Record<string, string> = {
  "cases.read": "See all cases", "cases.read_assigned": "See assigned cases", "cases.review": "Accept or reject reports",
  "cases.assign": "Assign officers", "cases.verify": "File site findings", "cases.resolve": "Resolve and reopen cases",
  "cases.enforce": "Record enforcement", "analytics.read": "See statistics", "users.manage": "Manage people",
  "messages.send": "Send messages", "ads.manage": "Manage sponsors", "rewards.manage": "Manage rewards",
  "audit.read": "Read the audit trail", "audit.purge": "Delete old logs", "settings.manage": "Change settings", "wallet.use": "Earn and spend points",
};

export function People() {
  const [staffOnly, setStaffOnly] = useState(true);
  const [q, setQ] = useState("");
  const { data, reload } = useLoad<{ users: any[]; roles: any[] }>(`/admin/users?staff=${staffOnly}${q ? `&q=${encodeURIComponent(q)}` : ""}`);
  const [create, setCreate] = useState<any | null>(null);
  const [showRoles, setShowRoles] = useState(false);
  const { busy, run } = useAction();
  const me = getSession()!.user.id;
  const patch = (id: string, body: object, done: string) => run(async () => { await api.send("PATCH", `/admin/users/${id}`, body); reload(); }, done);
  const set = (k: string) => (e: any) => setCreate({ ...create, [k]: e.target.value });
  const roles = data?.roles ?? [];
  return (
    <>
      <PageHead title="People and roles" sub="Everyone signs in at the same place. A person's role decides what they can see and do.">
        <button className="btn" onClick={() => setShowRoles(true)}>What each role can do</button>
        <button className="btn primary" onClick={() => setCreate({ name: "", identifier: "", password: "", role: "field_officer", organisation: "Mbarara City Council" })}><UserPlus size={17} /> Add person</button>
      </PageHead>
      <div className="row wrap" style={{ marginBottom: 14 }}>
        <div className="seg" role="group" aria-label="Who to list"><button aria-pressed={staffOnly} onClick={() => setStaffOnly(true)}>Officers</button><button aria-pressed={!staffOnly} onClick={() => setStaffOnly(false)}>Everyone</button></div>
        <input className="input" style={{ maxWidth: 300 }} placeholder="Search name, phone or e-mail" value={q} onChange={(e) => setQ(e.target.value)} aria-label="Search people" />
      </div>
      <div className="card flush">
        <table><thead><tr><th>Name</th><th>Sign-in</th><th>Role</th><th>Last seen</th><th>Access</th></tr></thead><tbody>
          {data?.users.map((u) => (
            <tr key={u.id}><td><b>{u.name}</b><br /><span className="muted small">{u.organisation}</span></td><td>{u.email ?? u.phone}</td>
              <td><select className="input" style={{ width: 190 }} value={u.role} disabled={u.id === me || busy} aria-label={`Role for ${u.name}`}
                onChange={(e) => patch(u.id, { role: e.target.value }, "Role changed")}>{roles.map((r) => <option key={r.key} value={r.key}>{r.label}</option>)}</select></td>
              <td className="muted small">{u.last_login_at ? fmtDate(u.last_login_at) : "Never"}</td>
              <td>{u.id === me ? <span className="muted small">You</span> : <button className={"btn sm" + (u.is_active ? "" : " primary")} disabled={busy}
                onClick={() => patch(u.id, { is_active: !u.is_active }, u.is_active ? "Access switched off" : "Access switched on")}>{u.is_active ? "Switch off" : "Switch on"}</button>}</td></tr>
          ))}
        </tbody></table>
      </div>
      {create && (
        <Dialog title="Add person" onClose={() => setCreate(null)}>
          <Field label="Full name"><input className="input" value={create.name} onChange={set("name")} /></Field>
          <Field label="Phone number or e-mail" hint="They will sign in with this."><input className="input" value={create.identifier} onChange={set("identifier")} /></Field>
          <Field label="Starting password" hint="At least 8 characters. Ask them to change it."><input className="input" value={create.password} onChange={set("password")} /></Field>
          <div className="grid g2"><Field label="Role"><select className="input" value={create.role} onChange={set("role")}>{roles.map((r) => <option key={r.key} value={r.key}>{r.label}</option>)}</select></Field>
            <Field label="Organisation"><input className="input" value={create.organisation} onChange={set("organisation")} /></Field></div>
          <div className="row" style={{ justifyContent: "flex-end" }}><button className="btn" onClick={() => setCreate(null)}>Cancel</button>
            <button className="btn primary" disabled={busy || create.name.length < 2 || create.password.length < 8}
              onClick={() => run(async () => { await api.send("POST", "/admin/users", create); setCreate(null); reload(); }, "Person added")}>Add person</button></div>
        </Dialog>
      )}
      {showRoles && (
        <Dialog title="What each role can do" wide onClose={() => setShowRoles(false)}>
          <div className="grid g2">{roles.map((r) => (
            <div key={r.key} className="card"><h3>{r.label}</h3><ul className="small" style={{ paddingLeft: 18, margin: "8px 0 0" }}>{r.permissions.map((p: string) => <li key={p}>{PERMISSION_WORDS[p] ?? p}</li>)}</ul></div>
          ))}</div>
        </Dialog>
      )}
    </>
  );
}
