import { Printer } from "lucide-react";
import { cat, STATUS } from "../domain";
import { PageHead, useLoad, Empty } from "../ui";

function HBars({ data, label, tone }: { data: Record<string, number>; label: (k: string) => string; tone: (k: string) => string }) {
  const rows = Object.entries(data).sort((a, b) => b[1] - a[1]);
  const max = Math.max(1, ...rows.map((r) => r[1]));
  return <div>{rows.map(([k, v]) => (
    <div className="hbar" key={k}><span>{label(k)}</span><div className="track"><i style={{ width: `${(v / max) * 100}%`, background: tone(k) }} /></div><b className="num">{v}</b></div>
  ))}</div>;
}

export function Analytics() {
  const { data: s } = useLoad<any>("/stats/overview");
  if (!s) return <PageHead title="Reports and trends" />;
  const max = Math.max(1, ...s.by_month.map((m: any) => m.total));
  const reporter = { registered: "Signed-in reporters", contact: "Left a phone or e-mail", anonymous: "Fully anonymous" } as Record<string, string>;
  return (
    <>
      <PageHead title="Reports and trends" sub="Counts come straight from the case records, so they can back budgets and council reports.">
        <button className="btn no-print" onClick={() => window.print()}><Printer size={17} /> Print or save as PDF</button>
      </PageHead>
      <div className="grid g2">
        <div className="card stack">
          <h3>Reports per month</h3>
          {s.by_month.length === 0 ? <Empty title="No reports yet" /> : (
            <div className="bars" role="img" aria-label={"Reports per month: " + s.by_month.map((m: any) => `${m.month} ${m.total}`).join(", ")}>
              {s.by_month.map((m: any, i: number) => (
                <div key={m.month}><b className="num small">{m.total}</b><i style={{ height: `${(m.total / max) * 100}%`, animationDelay: `${i * 60}ms` }} /><span className="muted small">{m.month.slice(5)}/{m.month.slice(2, 4)}</span></div>
              ))}
            </div>
          )}
        </div>
        <div className="card stack"><h3>By activity</h3><HBars data={s.by_category} label={(k) => cat(k).label} tone={(k) => cat(k).tone} /></div>
        <div className="card stack"><h3>By stage</h3><HBars data={s.by_status} label={(k) => STATUS[k] ?? k} tone={() => "var(--green)"} /></div>
        <div className="card stack"><h3>Who is reporting</h3><HBars data={s.by_reporter} label={(k) => reporter[k] ?? k} tone={() => "var(--water)"} />
          <p className="muted small">Identities are never shown to officers. This only counts how people chose to report.</p></div>
        <div className="card flush" style={{ gridColumn: "1 / -1" }}>
          <div className="card-head"><h3>Hot spots inside the buffer</h3><span className="muted small">Grouped to about 100 m</span></div>
          <table><thead><tr><th>Location</th><th>Reports</th><th></th></tr></thead><tbody>
            {s.hotspots.map((h: any) => (
              <tr key={`${h.lat},${h.lng}`}><td className="num">{h.lat.toFixed(3)}, {h.lng.toFixed(3)}</td><td><b>{h.count}</b></td>
                <td><a href={`https://www.google.com/maps?q=${h.lat},${h.lng}`} target="_blank" rel="noreferrer">Open in Google Maps</a></td></tr>
            ))}
            {s.hotspots.length === 0 && <tr><td colSpan={3} className="empty">No reports inside the buffer yet.</td></tr>}
          </tbody></table>
        </div>
      </div>
    </>
  );
}
