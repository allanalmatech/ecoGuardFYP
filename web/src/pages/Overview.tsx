import { useMemo, useState } from "react";
import { useNavigate } from "react-router-dom";
import { TriangleAlert } from "lucide-react";
import { RiverMap, type BoundaryShape } from "../components/RiverMap";
import { cat, STATUS, ago } from "../domain";
import { CategoryBadge, PageHead, useLoad } from "../ui";

const OPEN = "submitted,under_review,accepted,assigned,field_verified";

export function Overview() {
  const navigate = useNavigate();
  const stats = useLoad<any>("/stats/overview");
  const cases = useLoad<{ cases: any[] }>(`/cases?status=${OPEN}&limit=300`);
  const boundary = useLoad<{ boundary: BoundaryShape & { validated?: boolean } }>("/admin/boundary");
  const [inside, setInside] = useState(true);

  const shown = useMemo(() => (cases.data?.cases ?? []).filter((c) => !inside || c.in_buffer), [cases.data, inside]);
  const pins = shown.map((c) => ({ id: c.id, lat: c.lat, lng: c.lng, category: c.category, priority: c.priority, label: `${c.tracking_code} ${cat(c.category).label}` }));
  const urgent = shown.filter((c) => c.priority === "urgent").slice(0, 6);
  const s = stats.data;

  return (
    <>
      <PageHead title="Overview" sub="Open reports along the river, newest first. Pulsing pins are urgent: construction, sand mining or waste water inside the buffer.">
        <div className="seg" role="group" aria-label="Which reports to show">
          <button aria-pressed={inside} onClick={() => setInside(true)}>Inside buffer</button>
          <button aria-pressed={!inside} onClick={() => setInside(false)}>All open</button>
        </div>
      </PageHead>
      {boundary.data?.boundary && !boundary.data.boundary.validated && (
        <div className="banner" style={{ marginBottom: 16 }}>The river line is a provisional trace. Buffer results are indicative until officers validate the boundary in Settings.</div>
      )}
      <div className="grid" style={{ gridTemplateColumns: "minmax(0, 1fr) 340px", alignItems: "stretch" }}>
        <div className="card flush">
          <RiverMap height={580} pins={pins} boundary={boundary.data?.boundary ?? null} onSelect={(id) => navigate(`/desk/${id}`)} />
        </div>
        <div className="stack">
          <div className="card grid g2">
            <div className="stat"><span className="num">{s?.open ?? "..."}</span><span className="muted small">Open cases</span></div>
            <div className="stat"><span className="num" style={{ color: "var(--laterite)" }}>{s?.urgent_open ?? "..."}</span><span className="muted small">Urgent</span></div>
            <div className="stat"><span className="num">{s?.in_buffer ?? "..."}</span><span className="muted small">Inside buffer, all time</span></div>
            <div className="stat"><span className="num">{s?.median_hours_to_decision ?? "..."}<small style={{ fontSize: 15 }}> h</small></span><span className="muted small">Median time to decision</span></div>
          </div>
          <div className="card flush grow">
            <div className="card-head"><h3 className="row"><TriangleAlert size={17} color="var(--laterite)" /> Act on these first</h3></div>
            {urgent.length === 0 && <div className="empty small">No urgent cases are open.</div>}
            {urgent.map((c) => (
              <button key={c.id} className="row" style={{ all: "unset", display: "flex", gap: 12, padding: "11px 16px", borderBottom: "1px solid #e3e9e0", cursor: "pointer", width: "100%", boxSizing: "border-box" }}
                onClick={() => navigate(`/desk/${c.id}`)}>
                <CategoryBadge value={c.category} />
                <span className="grow"><b>{cat(c.category).label}</b><br /><span className="muted small">{STATUS[c.status]}, {Math.round(c.buffer_distance_m)} m from the bank</span></span>
                <span className="muted small">{ago(c.received_at)}</span>
              </button>
            ))}
          </div>
        </div>
      </div>
    </>
  );
}
