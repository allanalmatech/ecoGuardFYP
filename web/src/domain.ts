// Words and colours for the things officers see every day. Shape + text always accompany colour.
import { Construction, Sprout, Pickaxe, Beef, Droplets, Trash2, Axe, CircleHelp, type LucideIcon } from "lucide-react";

export const CATEGORIES: Record<string, { label: string; icon: LucideIcon; tone: string }> = {
  construction: { label: "Construction", icon: Construction, tone: "#b5432a" },
  sand_mining: { label: "Sand mining", icon: Pickaxe, tone: "#a8741a" },
  wastewater: { label: "Waste water", icon: Droplets, tone: "#1f6f86" },
  waste_dumping: { label: "Waste dumping", icon: Trash2, tone: "#6b5b4d" },
  cultivation: { label: "Cultivation", icon: Sprout, tone: "#17694a" },
  grazing: { label: "Grazing", icon: Beef, tone: "#5d7a2a" },
  vegetation_clearing: { label: "Vegetation clearing", icon: Axe, tone: "#3d5a44" },
  other: { label: "Other", icon: CircleHelp, tone: "#55635b" },
  none: { label: "Nothing found", icon: CircleHelp, tone: "#55635b" },
};
export const cat = (key?: string | null) => CATEGORIES[key ?? "other"] ?? CATEGORIES.other;

export const STATUS: Record<string, string> = {
  submitted: "Received", under_review: "Waiting for review", accepted: "Accepted", assigned: "With field officer",
  field_verified: "Site visited", resolved: "Resolved", rejected: "Not taken forward",
};

export const TRIAGE: Record<string, { label: string; hint: string }> = {
  screened: { label: "AI confident", hint: "Quick check" },
  needs_review: { label: "AI unsure", hint: "Look closely" },
  human_review: { label: "Human review", hint: "AI flagged or unavailable" },
};

export const REASONS: Record<string, string> = {
  ai_unavailable: "AI screening did not run", low_confidence: "Low AI confidence", medium_confidence: "Medium AI confidence",
  differs_from_reporter: "AI and reporter disagree on the type", no_concern_detected: "AI saw no environmental concern",
  not_environmental: "Photo may not show the environment", screenshot_or_edited: "Photo may be a screenshot or edited",
  indoor_scene: "Photo looks like it was taken indoors", poor_quality: "Photo is dark or blurred",
  outside_buffer: "Location is outside the 100 m buffer", buffer_unknown: "No river boundary to check against",
  faces_visible: "People's faces are visible",
};

export const ENFORCEMENT: Record<string, string> = {
  warning: "Warning", restoration_order: "Restoration order", fine: "Fine", arrest: "Arrest", court: "Court case",
};

export const fmtDate = (iso?: string | null) =>
  iso ? new Date(iso).toLocaleString("en-UG", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" }) : "";
export const ago = (iso: string) => {
  const mins = Math.max(1, Math.round((Date.now() - new Date(iso).getTime()) / 60000));
  if (mins < 60) return `${mins} min ago`;
  if (mins < 1440) return `${Math.round(mins / 60)} h ago`;
  return `${Math.round(mins / 1440)} d ago`;
};
export const ugx = (n: number) => "UGX " + n.toLocaleString("en-UG");
