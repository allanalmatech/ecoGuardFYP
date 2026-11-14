import { useState } from "react";
import { Send, Trash2 } from "lucide-react";
import { api } from "../api";
import { fmtDate } from "../domain";
import { Empty, Field, PageHead, useAction, useLoad } from "../ui";

const AUDIENCE: Record<string, string> = { all: "Everyone", reporters: "Community", staff: "Officers" };
const KIND: Record<string, string> = { news: "News", alert: "Alert", update: "App update" };

export function Broadcasts() {
  const list = useLoad<{ messages: any[] }>("/admin/messages");
  const [form, setForm] = useState({ title: "", body: "", kind: "news", audience: "all" });
  const { busy, run } = useAction();
  const set = (k: string) => (e: any) => setForm({ ...form, [k]: e.target.value });
  const send = () => run(async () => { await api.send("POST", "/admin/messages", form); setForm({ ...form, title: "", body: "" }); list.reload(); }, "Message sent");
  return (
    <>
      <PageHead title="Messages" sub="News and alerts appear in the app's inbox. Phones that are offline receive them the next time they connect." />
      <div className="grid" style={{ gridTemplateColumns: "380px 1fr", alignItems: "start" }}>
        <div className="card stack">
          <h3>New message</h3>
          <Field label="Title"><input className="input" value={form.title} onChange={set("title")} maxLength={160} /></Field>
          <Field label="Message" hint="Keep it short and plain. Many readers use a second language."><textarea className="input" style={{ minHeight: 130 }} value={form.body} onChange={set("body")} /></Field>
          <div className="grid g2">
            <Field label="Type"><select className="input" value={form.kind} onChange={set("kind")}>{Object.entries(KIND).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
            <Field label="Send to"><select className="input" value={form.audience} onChange={set("audience")}>{Object.entries(AUDIENCE).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
          </div>
          <button className="btn primary" disabled={busy || form.title.length < 3 || form.body.length < 3} onClick={send}><Send size={17} /> Send message</button>
        </div>
        <div className="card flush">
          <div className="card-head"><h3>Sent</h3></div>
          {list.data?.messages.length === 0 && <Empty title="No messages yet">Your first message will appear here.</Empty>}
          {list.data?.messages.map((m) => (
            <div key={m.id} className="row" style={{ padding: "13px 18px", borderBottom: "1px solid #e3e9e0", alignItems: "flex-start" }}>
              <div className="grow"><b>{m.title}</b><p className="small">{m.body}</p>
                <div className="row small muted" style={{ marginTop: 6 }}><span className={"tag " + (m.kind === "alert" ? "warn" : "")}>{KIND[m.kind] ?? m.kind}</span><span>{AUDIENCE[m.audience]}</span><span>{fmtDate(m.at)}</span></div></div>
              <button className="btn ghost sm" aria-label={`Delete ${m.title}`} onClick={() => run(async () => { await api.send("DELETE", `/admin/messages/${m.id}`); list.reload(); }, "Message deleted")}><Trash2 size={16} /></button>
            </div>
          ))}
        </div>
      </div>
    </>
  );
}
