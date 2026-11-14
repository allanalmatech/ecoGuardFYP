// Leaflet map with the river line, the protected buffer drawn to scale, and case pins.
import { useEffect, useRef } from "react";
import L from "leaflet";
import { cat } from "../domain";

export type Pin = { id: string; lat: number; lng: number; category: string; priority?: string; label: string };
export type BoundaryShape = { points: [number, number][]; buffer_m: number; half_width_m: number } | null;

// At zoom z one screen pixel covers this many metres on the ground (near the equator).
const metresPerPixel = (lat: number, zoom: number) => (156543.03 * Math.cos((lat * Math.PI) / 180)) / 2 ** zoom;

export function RiverMap({ pins, boundary, selected, onSelect, focus, height = 300 }: {
  pins: Pin[]; boundary: BoundaryShape; selected?: string | null; onSelect?: (id: string) => void; focus?: [number, number] | null; height?: number;
}) {
  const el = useRef<HTMLDivElement>(null);
  const map = useRef<L.Map | null>(null);
  const layers = useRef<{ pins: L.LayerGroup; river: L.LayerGroup } | null>(null);

  useEffect(() => {
    if (!el.current || map.current) return;
    const m = L.map(el.current, { zoomControl: true, attributionControl: true }).setView([-0.6185, 30.652], 14);
    L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", { maxZoom: 19, attribution: "&copy; OpenStreetMap contributors" }).addTo(m);
    layers.current = { river: L.layerGroup().addTo(m), pins: L.layerGroup().addTo(m) };
    map.current = m;
    return () => { m.remove(); map.current = null; };
  }, []);

  useEffect(() => {
    const m = map.current, group = layers.current?.river;
    if (!m || !group) return;
    const draw = () => {
      group.clearLayers();
      if (!boundary) return;
      const reach = boundary.buffer_m + boundary.half_width_m;
      const px = (2 * reach) / metresPerPixel(boundary.points[0][0], m.getZoom());
      // The buffer is a wide translucent stroke along the river, so its width is true to scale.
      L.polyline(boundary.points, { color: "#b5432a", weight: Math.max(px, 6), opacity: 0.2, lineCap: "round", interactive: false }).addTo(group);
      L.polyline(boundary.points, { color: "#1f6f86", weight: 4, opacity: 0.95, interactive: false }).addTo(group);
    };
    draw();
    m.on("zoomend", draw);
    return () => { m.off("zoomend", draw); };
  }, [boundary]);

  useEffect(() => {
    const group = layers.current?.pins;
    if (!group) return;
    group.clearLayers();
    for (const p of pins) {
      const urgent = p.priority === "urgent";
      const icon = L.divIcon({ className: "", iconSize: [26, 26], iconAnchor: [13, 26],
        html: `<div class="pin${urgent ? " urgent" : ""}" style="background:${cat(p.category).tone};${p.id === selected ? "outline:3px solid #0c2a20;" : ""}"></div>` });
      const marker = L.marker([p.lat, p.lng], { icon, title: p.label, keyboard: true }).addTo(group);
      marker.bindTooltip(p.label);
      if (onSelect) marker.on("click", () => onSelect(p.id));
    }
  }, [pins, selected, onSelect]);

  useEffect(() => { if (focus && map.current) map.current.setView(focus, 17, { animate: true }); }, [focus?.[0], focus?.[1]]);

  return <div ref={el} className="map" style={{ height }} role="application" aria-label="Map of reports along River Rwizi" />;
}
