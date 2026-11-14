// The case workspace: queue on the left, the selected case on the right, actions pinned below.
import { useEffect, useMemo, useState } from "react";
import { useNavigate, useParams, Routes, Route } from "react-router-dom";
import { Bot, MapPin, ShieldCheck, FileText, UserRoundCheck, Gavel, Mic, RotateCcw, Check, X as XIcon, MessageCircleQuestion } from "lucide-react";
import { api, can, getSession } from "../api";
import { RiverMap, type BoundaryShape } from "../components/RiverMap";
import { CATEGORIES, ENFORCEMENT, REASONS, STATUS, TRIAGE, ago, cat, fmtDate, ugx } from "../domain";
import { AuthImage, CategoryBadge, Confidence, Dialog, Empty, Field, PageHead, confidenceWord, useAction, useLoad } from "../ui";

const VIEWS: Record<string, { label: string; query: string }> = {
  waiting: { label: "Waiting", query: "status=submitted,under_review" },
  active: { label: "In progress", query: "status=accepted,assigned,field_verified" },
  closed: { label: "Closed", query: "status=resolved,rejected" },
};
const TRIAGE_ORDER = ["human_review", "needs_review", "screened"];

export function Desk() {
  return <Routes><Route path=":id?" element={<DeskView />} /></Routes>;
}

function DeskView() {
  const { id } = useParams();
  const navigate = useNavigate();
  const assignedOnly = !can("cases.read");
  const [view, setView] = useState(assignedOnly ? "active" : "waiting");
  const [triage, setTriage] = useState("");
  const [q, setQ] = useState("");
  const list = useLoad<{ cases: any[] }>(`/cases?${VIEWS[view].query}${triage ? `&triage=${triage}` : ""}${q ? `&q=${encodeURIComponent(q)}` : ""}`);
  const boundary = useLoad<{ boundary: BoundaryShape }>("/admin/boundary");

  const cases = useMemo(() => {
    const rows = [...(list.data?.cases ?? [])];
    // Waiting queue: urgent first, then the ones that most need a human.
    if (view === "waiting") rows.sort((a, b) => (b.priority === "urgent" ? 1 : 0) - (a.priority === "urgent" ? 1 : 0) || TRIAGE_ORDER.indexOf(a.triage) - TRIAGE_ORDER.indexOf(b.triage));
    return rows;
  }, [list.data, view]);

  useEffect(() => { if (!id && cases.length) navigate(`/desk/${cases[0].id}`, { replace: true }); }, [id, cases, navigate]);

  return (
    <>
      <PageHead title="Cases" sub={assignedOnly ? "Cases assigned to you for a site visit." : "AI screening sorts the queue. You make every decision."}>
        <div className="seg" role="group" aria-label="Queue">
          {Object.entries(VIEWS).map(([k, v]) => <button key={k} aria-pressed={view === k} onClick={() => { setView(k); navigate("/desk"); }}>{v.label}</button>)}
        </div>
      </PageHead>
      <div className="desk">
        <div className="card flush" style={{ display: "flex", flexDirection: "column" }}>
          <div className="card-head" style={{ display: "grid", gap: 8 }}>
            <input className="input" placeholder="Search by code or words" value={q} onChange={(e) => setQ(e.target.value)} aria-label="Search cases" />
            {view === "waiting" && (
              <select className="input" value={triage} onChange={(e) => setTriage(e.target.value)} aria-label="Filter by AI screening">
                <option value="">All screening results</option>
                {Object.entries(TRIAGE).map(([k, v]) => <option key={k} value={k}>{v.label}</option>)}
              </select>
            )}
          </div>
          <div className="queue grow">
            {list.loading && [0, 1, 2, 3].map((i) => <div key={i} className="skeleton" style={{ height: 62, margin: 12 }} />)}
            {list.error && <div className="banner bad" style={{ margin: 12 }}>{list.error}</div>}
            {!list.loading && cases.length === 0 && <Empty title="Nothing here">No cases match this view.</Empty>}
            {cases.map((c) => (
              <button key={c.id} aria-current={c.id === id} onClick={() => navigate(`/desk/${c.id}`)}>
                <AuthImage src={c.thumb_url} alt="" className="thumb" />
                <span className="grow" style={{ display: "grid", gap: 3 }}>
                  <span className="row between"><b>{cat(c.category).label}</b><span className="muted small">{ago(c.received_at)}</span></span>
                  <span className="row wrap" style={{ gap: 6 }}>
                    {c.priority === "urgent" && <span className="tag urgent">Urgent</span>}
                    {c.in_buffer ? <span className="tag in">In buffer</span> : c.in_buffer === false ? <span className="tag out">Outside</span> : null}
                    {view === "waiting" ? <span className={"tag " + (c.triage === "screened" ? "ok" : c.triage === "needs_review" ? "warn" : "info")}>{TRIAGE[c.triage]?.label}</span>
                      : <span className="tag">{STATUS[c.status]}</span>}
                  </span>
                  <span className="muted small num">{c.tracking_code}</span>
                </span>
              </button>
            ))}
          </div>
        </div>
        {id ? <CaseDetail key={id} id={id} boundary={boundary.data?.boundary ?? null} onChanged={list.reload} />
          : <div className="card"><Empty title="Choose a case">Pick a case from the list to see its evidence.</Empty></div>}
      </div>
    </>
  );
}

function CaseDetail({ id, boundary, onChanged }: { id: string; boundary: BoundaryShape; onChanged: () => void }) {
  const { data: c, error, setData } = useLoad<any>(`/cases/${id}`);
  const [dialog, setDialog] = useState<string | null>(null);
  const [zoom, setZoom] = useState<string | null>(null);
  if (error) return <div className="card"><div className="banner bad">{error}</div></div>;
  if (!c) return <div className="card"><div className="skeleton" style={{ height: 300 }} /></div>;

  const done = (next: any) => { setData(next); setDialog(null); onChanged(); };
  const photo = c.evidence.find((e: any) => e.kind === "photo");
  const voice = c.evidence.find((e: any) => e.kind === "voice");
  const fieldPhotos = c.evidence.filter((e: any) => e.kind === "field_photo");
  const me = getSession()!.user;
  const s = c.status;
  const reporter = { registered: "Signed-in reporter", contact: "Left contact details", anonymous: "Anonymous" }[c.reporter as string];

  return (
    <div className="card flush detail" style={{ display: "flex", flexDirection: "column" }}>
      <div className="card-head">
        <div className="row"><CategoryBadge value={c.category} size={38} />
          <div><h2>{cat(c.category).label}</h2><span className="muted small num">{c.tracking_code}, {STATUS[s]}</span></div></div>
        <div className="row wrap">
          {c.priority === "urgent" && <span className="tag urgent">Urgent</span>}
          <span className="tag"><ShieldCheck size={14} /> {reporter}</span>
        </div>
      </div>
      <div className="detail-body grow">
        <div className="evidence">
          <div className="stack">
            <AuthImage src={photo?.url ?? null} alt="Photo sent by the reporter" className="photo" onClick={() => setZoom(photo?.url)} />
            {photo && <p className="muted small">Taken {fmtDate(c.captured_at)}, received {fmtDate(c.received_at)}.
              {photo.captured_hash_matches === true && " File matches the fingerprint made on the phone."}
              {photo.captured_hash_matches === false && " Warning: file differs from the fingerprint made on the phone."}</p>}
            {c.description && <div><h3>Reporter's words</h3><p>{c.description}</p></div>}
            {voice && <VoiceNote url={voice.url} />}
            {fieldPhotos.length > 0 && <div><h3>Field photos</h3><div className="row wrap" style={{ marginTop: 8 }}>
              {fieldPhotos.map((e: any) => <AuthImage key={e.id} src={e.thumb_url} alt="Field photo" className="thumb" onClick={() => setZoom(e.url)} />)}</div></div>}
          </div>
          <div className="stack">
            <section className="ai-panel" aria-label="AI screening">
              <div className="row between"><h3 className="row"><Bot size={18} /> AI screening</h3><span className="small muted">Advisory only</span></div>
              {c.ai_status === "done" ? (<>
                <div className="row between"><b style={{ fontSize: 17 }}>{cat(c.ai_category).label}</b>
                  <span className="num" style={{ fontSize: 22, fontWeight: 650 }}>{Math.round(c.ai_confidence * 100)}%<small className="muted" style={{ fontSize: 13 }}> {confidenceWord(c.ai_confidence)}</small></span></div>
                <Confidence value={c.ai_confidence} />
                {c.ai_summary && <p className="small">{c.ai_summary}</p>}
              </>) : <p className="small">{c.ai_status === "pending" ? "Screening is still running." : "Screening did not run for this photo, so it needs a full human review."}</p>}
              {c.triage_reasons.length > 0 && <ul className="small" style={{ margin: 0, paddingLeft: 18 }}>{c.triage_reasons.map((r: string) => <li key={r}>{REASONS[r] ?? r}</li>)}</ul>}
              {c.category_reported && <p className="small muted">Reporter chose: {cat(c.category_reported).label}</p>}
            </section>
            <div>
              <RiverMap height={220} boundary={boundary} focus={[c.lat, c.lng]} pins={[{ id: c.id, lat: c.lat, lng: c.lng, category: c.category, priority: c.priority, label: c.tracking_code }]} />
            </div>
            <p className="small row wrap"><MapPin size={15} />
              {c.in_buffer === null ? "No boundary to check against." : <b>{c.in_buffer ? "Inside" : "Outside"} the buffer, {Math.round(c.buffer_distance_m)} m from the bank.</b>}
              <span className="muted">GPS accurate to about {Math.round(c.accuracy_m ?? 0)} m.</span>
              <a href={`https://www.google.com/maps?q=${c.lat},${c.lng}`} target="_blank" rel="noreferrer">Open in Google Maps</a></p>
            {c.structure_status !== "unknown" && <span className="tag info">Structure: {c.structure_status === "historical" ? "existed before the regulations" : "new"}</span>}
          </div>
        </div>
        {c.actions.length > 0 && <div><h3>Enforcement record</h3><table style={{ marginTop: 8 }}><tbody>
          {c.actions.map((a: any) => <tr key={a.id}><td><b>{ENFORCEMENT[a.kind]}</b></td><td>{a.note}</td><td>{a.amount_ugx ? ugx(a.amount_ugx) : ""}</td><td className="muted small">{a.actor}, {fmtDate(a.at)}</td></tr>)}
        </tbody></table></div>}
        <div><h3 style={{ marginBottom: 10 }}>History</h3><ol className="timeline">
          {c.timeline.map((e: any, i: number) => <li key={i}><div><b>{STATUS[e.type] ?? e.type.replace(/_/g, " ")}</b> <span className="muted small">{e.actor}, {fmtDate(e.at)}{!e.public && ", internal"}</span>{e.note && <p className="small">{e.note}</p>}</div></li>)}
        </ol></div>
      </div>
      <div className="actionbar">
        {can("cases.review") && ["submitted", "under_review"].includes(s) && <>
          <button className="btn primary" onClick={() => setDialog("accept")}><Check size={17} /> Accept</button>
          <button className="btn" onClick={() => setDialog("request_info")}><MessageCircleQuestion size={17} /> Ask reporter</button>
          <button className="btn danger" onClick={() => setDialog("reject")}><XIcon size={17} /> Reject</button></>}
        {can("cases.assign") && ["accepted", "assigned"].includes(s) && <button className="btn primary" onClick={() => setDialog("assign")}><UserRoundCheck size={17} /> {s === "assigned" ? "Reassign" : "Assign officer"}</button>}
        {can("cases.verify") && s === "assigned" && (c.assigned_to === me.id || can("cases.assign")) && <button className="btn primary" onClick={() => setDialog("verify")}><MapPin size={17} /> File site finding</button>}
        {can("cases.enforce") && !["submitted", "under_review", "rejected"].includes(s) && <button className="btn" onClick={() => setDialog("enforce")}><Gavel size={17} /> Record enforcement</button>}
        {can("cases.resolve") && ["accepted", "field_verified"].includes(s) && <button className="btn primary" onClick={() => setDialog("resolve")}><Check size={17} /> Resolve</button>}
        {can("cases.resolve") && ["resolved", "rejected"].includes(s) && <button className="btn" onClick={() => setDialog("reopen")}><RotateCcw size={17} /> Reopen</button>}
        <span className="grow" />
        {c.assigned_to_name && <span className="muted small">Officer: {c.assigned_to_name}</span>}
        {(can("cases.enforce") || can("cases.review")) && <button className="btn ghost" onClick={() => setDialog("pack")}><FileText size={17} /> Evidence pack</button>}
      </div>
      {dialog && ["accept", "reject", "request_info"].includes(dialog) && <ReviewDialog c={c} decision={dialog} onClose={() => setDialog(null)} onDone={done} />}
      {dialog === "assign" && <AssignDialog c={c} onClose={() => setDialog(null)} onDone={done} />}
      {dialog === "verify" && <VerifyDialog c={c} onClose={() => setDialog(null)} onDone={done} />}
      {dialog === "enforce" && <EnforceDialog c={c} onClose={() => setDialog(null)} onDone={done} />}
      {(dialog === "resolve" || dialog === "reopen") && <NoteDialog c={c} kind={dialog} onClose={() => setDialog(null)} onDone={done} />}
      {dialog === "pack" && <PackDialog id={c.id} onClose={() => setDialog(null)} />}
      {zoom && <Dialog title="Evidence" wide onClose={() => setZoom(null)}><AuthImage src={zoom} alt="Evidence, full size" className="photo" /></Dialog>}
    </div>
  );
}

function VoiceNote({ url }: { url: string }) {
  const [src, setSrc] = useState<string | null>(null);
  return src ? <audio controls src={src} style={{ width: "100%" }} />
    : <button className="btn" onClick={async () => setSrc(URL.createObjectURL(await api.blob(url)))}><Mic size={17} /> Play the reporter's voice note</button>;
}

type DProps = { c: any; onClose: () => void; onDone: (next: any) => void };

function ReviewDialog({ c, decision, onClose, onDone }: DProps & { decision: string }) {
  const [note, setNote] = useState("");
  const [category, setCategory] = useState(c.category);
  const [structure, setStructure] = useState(c.structure_status);
  const { busy, run } = useAction();
  const titles: Record<string, string> = { accept: "Accept this report", reject: "Reject this report", request_info: "Ask the reporter for more" };
  const needsNote = decision !== "accept";
  return (
    <Dialog title={titles[decision]} onClose={onClose}>
      {decision === "accept" && <>
        <Field label="Activity" hint="Change this if the AI or the reporter got it wrong."><select className="input" value={category} onChange={(e) => setCategory(e.target.value)}>
          {Object.entries(CATEGORIES).filter(([k]) => k !== "none").map(([k, v]) => <option key={k} value={k}>{v.label}</option>)}</select></Field>
        {category === "construction" && <Field label="Is the structure new?" hint="Structures from before the buffer regulations are protected.">
          <select className="input" value={structure} onChange={(e) => setStructure(e.target.value)}><option value="unknown">Not sure yet</option><option value="new">New structure</option><option value="historical">Existed before the regulations</option></select></Field>}
      </>}
      <Field label={needsNote ? "Message to the reporter" : "Note (optional)"} hint={needsNote ? "The reporter sees this in the app." : undefined}>
        <textarea className="input" value={note} onChange={(e) => setNote(e.target.value)} /></Field>
      <div className="row" style={{ justifyContent: "flex-end" }}><button className="btn" onClick={onClose}>Cancel</button>
        <button className={"btn " + (decision === "reject" ? "danger" : "primary")} disabled={busy || (needsNote && note.trim().length < 5)}
          onClick={() => run(async () => onDone(await api.send("POST", `/cases/${c.id}/review`, { decision, note, category, structure_status: structure })), "Saved")}>{titles[decision]}</button></div>
    </Dialog>
  );
}

function AssignDialog({ c, onClose, onDone }: DProps) {
  const { data } = useLoad<{ officers: any[] }>("/officers");
  const [officer, setOfficer] = useState(c.assigned_to ?? "");
  const [note, setNote] = useState("");
  const { busy, run } = useAction();
  return (
    <Dialog title="Assign a field officer" onClose={onClose}>
      <div className="stack" role="radiogroup" aria-label="Officer">
        {data?.officers.map((o) => (
          <label key={o.id} className="row card" style={{ padding: 12, cursor: "pointer", borderColor: officer === o.id ? "var(--green)" : undefined }}>
            <input type="radio" name="officer" checked={officer === o.id} onChange={() => setOfficer(o.id)} />
            <span className="grow"><b>{o.name}</b></span><span className="muted small">{o.open_cases} open {o.open_cases === 1 ? "case" : "cases"}</span></label>
        ))}
      </div>
      <Field label="Instructions (optional)"><textarea className="input" value={note} onChange={(e) => setNote(e.target.value)} /></Field>
      <div className="row" style={{ justifyContent: "flex-end" }}><button className="btn" onClick={onClose}>Cancel</button>
        <button className="btn primary" disabled={busy || !officer} onClick={() => run(async () => onDone(await api.send("POST", `/cases/${c.id}/assign`, { officer_id: officer, note })), "Officer assigned")}>Assign officer</button></div>
    </Dialog>
  );
}

function VerifyDialog({ c, onClose, onDone }: DProps) {
  const [confirmed, setConfirmed] = useState(true);
  const [note, setNote] = useState("");
  const [structure, setStructure] = useState(c.structure_status);
  const [file, setFile] = useState<File | null>(null);
  const { busy, run } = useAction();
  const submit = () => run(async () => {
    const form = new FormData();
    form.set("confirmed", String(confirmed)); form.set("note", note); form.set("structure_status", structure);
    if (file) form.set("photo", file);
    onDone(await api.send("POST", `/cases/${c.id}/verify`, form));
  }, "Site finding filed");
  return (
    <Dialog title="File site finding" onClose={onClose}>
      <div className="seg" role="group" aria-label="Finding"><button aria-pressed={confirmed} onClick={() => setConfirmed(true)}>Confirmed on site</button><button aria-pressed={!confirmed} onClick={() => setConfirmed(false)}>Not confirmed</button></div>
      <Field label="What you found"><textarea className="input" value={note} onChange={(e) => setNote(e.target.value)} /></Field>
      {c.category === "construction" && <Field label="Structure"><select className="input" value={structure} onChange={(e) => setStructure(e.target.value)}><option value="unknown">Not sure</option><option value="new">New structure</option><option value="historical">Existed before the regulations</option></select></Field>}
      <Field label="Photo from the site (optional)"><input className="input" type="file" accept="image/*" capture="environment" onChange={(e) => setFile(e.target.files?.[0] ?? null)} /></Field>
      <div className="row" style={{ justifyContent: "flex-end" }}><button className="btn" onClick={onClose}>Cancel</button><button className="btn primary" disabled={busy || note.trim().length < 5} onClick={submit}>File site finding</button></div>
    </Dialog>
  );
}

function EnforceDialog({ c, onClose, onDone }: DProps) {
  const [kind, setKind] = useState("warning");
  const [note, setNote] = useState("");
  const [amount, setAmount] = useState("");
  const { busy, run } = useAction();
  return (
    <Dialog title="Record enforcement" onClose={onClose}>
      <Field label="Step taken"><select className="input" value={kind} onChange={(e) => setKind(e.target.value)}>{Object.entries(ENFORCEMENT).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
      {kind === "fine" && <Field label="Amount in UGX"><input className="input" inputMode="numeric" value={amount} onChange={(e) => setAmount(e.target.value.replace(/\D/g, ""))} /></Field>}
      <Field label="Details"><textarea className="input" value={note} onChange={(e) => setNote(e.target.value)} /></Field>
      <div className="row" style={{ justifyContent: "flex-end" }}><button className="btn" onClick={onClose}>Cancel</button>
        <button className="btn primary" disabled={busy} onClick={() => run(async () => onDone(await api.send("POST", `/cases/${c.id}/enforcement`, { kind, note, amount_ugx: amount ? Number(amount) : null })), "Enforcement recorded")}>Record enforcement</button></div>
    </Dialog>
  );
}

function NoteDialog({ c, kind, onClose, onDone }: DProps & { kind: string }) {
  const [note, setNote] = useState("");
  const { busy, run } = useAction();
  const title = kind === "resolve" ? "Resolve this case" : "Reopen this case";
  return (
    <Dialog title={title} onClose={onClose}>
      <Field label={kind === "resolve" ? "Outcome" : "Reason"} hint={kind === "resolve" ? "The reporter sees this." : undefined}><textarea className="input" value={note} onChange={(e) => setNote(e.target.value)} /></Field>
      <div className="row" style={{ justifyContent: "flex-end" }}><button className="btn" onClick={onClose}>Cancel</button>
        <button className="btn primary" disabled={busy || note.trim().length < 5} onClick={() => run(async () => onDone(await api.send("POST", `/cases/${c.id}/${kind}`, { note })), "Saved")}>{title}</button></div>
    </Dialog>
  );
}

function PackDialog({ id, onClose }: { id: string; onClose: () => void }) {
  const { data: p, error } = useLoad<any>(`/cases/${id}/evidence-pack`);
  return (
    <Dialog title="Evidence pack" wide onClose={onClose}>
      {error && <div className="banner bad">{error}</div>}
      {p && <div className="stack" id="pack">
        <p className="muted small">Generated {fmtDate(p.generated_at)} by {p.generated_by}. {p.notice}</p>
        <table><tbody>
          <tr><th>Case</th><td className="num">{p.case.tracking_code}</td></tr>
          <tr><th>Activity</th><td>{cat(p.case.category).label}</td></tr>
          <tr><th>Captured</th><td>{new Date(p.case.captured_at).toUTCString()}</td></tr>
          <tr><th>Coordinates</th><td className="num">{p.case.lat.toFixed(6)}, {p.case.lng.toFixed(6)} (about {Math.round(p.case.accuracy_m ?? 0)} m accuracy)</td></tr>
          <tr><th>Buffer check</th><td>{p.case.in_buffer ? "Inside" : "Outside"} the protected zone, {p.case.buffer_distance_m} m from the bank</td></tr>
          <tr><th>Outcome</th><td>{STATUS[p.case.status]}{p.case.resolution_note ? `: ${p.case.resolution_note}` : ""}</td></tr>
        </tbody></table>
        <h3>Evidence files</h3>
        <table><thead><tr><th>Type</th><th>SHA-256 fingerprint</th><th>Integrity</th></tr></thead><tbody>
          {p.case.evidence.map((e: any) => <tr key={e.id}><td>{e.kind.replace("_", " ")}</td><td className="num small" style={{ wordBreak: "break-all" }}>{e.sha256}</td>
            <td>{e.file_intact ? <span className="tag ok">Unchanged since upload</span> : <span className="tag urgent">File changed</span>}</td></tr>)}
        </tbody></table>
        <h3>Enforcement</h3>
        {p.case.actions.length === 0 ? <p className="muted small">None recorded.</p> : <table><tbody>{p.case.actions.map((a: any) => <tr key={a.id}><td>{ENFORCEMENT[a.kind]}</td><td>{a.note}</td><td className="small muted">{a.actor}, {fmtDate(a.at)}</td></tr>)}</tbody></table>}
        <h3>Record of handling</h3>
        <table><thead><tr><th>When (UTC)</th><th>Who</th><th>Action</th></tr></thead><tbody>
          {p.audit_trail.map((a: any) => <tr key={a.id}><td className="small num">{a.at.replace("T", " ").replace("Z", "")}</td><td>{a.actor} <span className="muted small">{a.role}</span></td><td>{a.action}</td></tr>)}
        </tbody></table>
        <div className="row no-print" style={{ justifyContent: "flex-end" }}><button className="btn primary" onClick={() => window.print()}><FileText size={17} /> Print or save as PDF</button></div>
      </div>}
    </Dialog>
  );
}
