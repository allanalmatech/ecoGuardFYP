import { useEffect, useState } from "react";
import { NavLink, Navigate, Route, Routes, useNavigate } from "react-router-dom";
import { ClipboardCheck, LayoutDashboard, ChartColumn, Gift, Megaphone, BadgeDollarSign, Users, ScrollText, SlidersHorizontal, LogOut, type LucideIcon } from "lucide-react";
import { api, can, getSession, saveSession, setExpireHandler } from "./api";
import { Login } from "./pages/Login";
import { Overview } from "./pages/Overview";
import { Desk } from "./pages/Desk";
import { Analytics } from "./pages/Analytics";
import { Rewards } from "./pages/Rewards";
import { Broadcasts } from "./pages/Broadcasts";
import { Sponsors } from "./pages/Sponsors";
import { People } from "./pages/People";
import { Audit } from "./pages/Audit";
import { Settings } from "./pages/Settings";

type Item = { to: string; label: string; icon: LucideIcon; needs: string[]; el: JSX.Element; group: string };

// One list drives both the menu and the routes, so a role never sees a link it cannot open.
const ITEMS: Item[] = [
  { to: "/overview", label: "Overview", icon: LayoutDashboard, needs: ["analytics.read"], el: <Overview />, group: "Work" },
  { to: "/desk", label: "Cases", icon: ClipboardCheck, needs: ["cases.read", "cases.read_assigned"], el: <Desk />, group: "Work" },
  { to: "/analytics", label: "Reports and trends", icon: ChartColumn, needs: ["analytics.read"], el: <Analytics />, group: "Work" },
  { to: "/broadcasts", label: "Messages", icon: Megaphone, needs: ["messages.send"], el: <Broadcasts />, group: "Community" },
  { to: "/rewards", label: "Rewards", icon: Gift, needs: ["rewards.manage"], el: <Rewards />, group: "Community" },
  { to: "/sponsors", label: "Sponsors", icon: BadgeDollarSign, needs: ["ads.manage"], el: <Sponsors />, group: "Community" },
  { to: "/people", label: "People and roles", icon: Users, needs: ["users.manage"], el: <People />, group: "System" },
  { to: "/audit", label: "Audit trail", icon: ScrollText, needs: ["audit.read"], el: <Audit />, group: "System" },
  { to: "/settings", label: "Settings", icon: SlidersHorizontal, needs: ["settings.manage"], el: <Settings />, group: "System" },
];

export function App() {
  const [user, setUser] = useState(getSession()?.user ?? null);
  const navigate = useNavigate();
  const [waiting, setWaiting] = useState(0);

  useEffect(() => { setExpireHandler(() => setUser(null)); }, []);
  useEffect(() => {
    if (!user || !can("cases.read")) return;
    const load = () => api.get("/cases?status=submitted,under_review&limit=500").then((d) => setWaiting(d.cases.length)).catch(() => {});
    load();
    const timer = window.setInterval(load, 30000);
    return () => window.clearInterval(timer);
  }, [user]);

  if (!user) return <Login onDone={(u) => { setUser(u); navigate("/"); }} />;
  if (user.role === "reporter") {
    return (
      <div className="login-form" style={{ minHeight: "100%" }}><div className="card stack" style={{ maxWidth: 440 }}>
        <h2>This portal is for officers</h2>
        <p className="muted">Your account is a community reporter account. Use the EcoGuard app on your phone to send and follow reports.</p>
        <button className="btn" onClick={() => { saveSession(null); setUser(null); }}>Sign out</button>
      </div></div>
    );
  }

  const allowed = ITEMS.filter((i) => i.needs.some(can));
  const groups = [...new Set(allowed.map((i) => i.group))];
  return (
    <div className="shell">
      <aside className="rail">
        <div className="brand"><img src="./mark.svg" alt="" /><span>EcoGuard</span></div>
        <nav className="nav" aria-label="Main">
          {groups.map((g) => (
            <div key={g} style={{ display: "contents" }}>
              <div className="nav-group">{g}</div>
              {allowed.filter((i) => i.group === g).map((i) => (
                <NavLink key={i.to} to={i.to} title={i.label}>
                  <i.icon size={19} aria-hidden /><span>{i.label}</span>
                  {i.to === "/desk" && waiting > 0 && <span className="count" aria-label={`${waiting} waiting`}>{waiting}</span>}
                </NavLink>
              ))}
            </div>
          ))}
        </nav>
        <div className="me">
          <b>{user.name}</b>{user.role_label}
          <button className="btn ghost sm" style={{ color: "#c9d8cd", marginTop: 8, paddingLeft: 0, display: "flex" }}
            onClick={() => { saveSession(null); setUser(null); }}><LogOut size={16} /> Sign out</button>
        </div>
      </aside>
      <main className="main">
        <Routes>
          {allowed.map((i) => <Route key={i.to} path={i.to + "/*"} element={i.el} />)}
          <Route path="*" element={<Navigate to={allowed[0]?.to ?? "/desk"} replace />} />
        </Routes>
      </main>
    </div>
  );
}
