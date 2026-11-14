import json

from app.services import ai, geo, triage
from app.models import Report
from tests.conftest import login, photo_bytes, send_report


def test_geo_distance_and_buffer():
    line = [[0.0, 30.0], [0.0, 30.01]]
    d = geo.distance_to_line_m(0.0009, 30.005, line)  # ~100 m north of the line
    assert 99 < d < 101
    assert geo.check_buffer(0.0009, 30.005, line, 100, 10) == (round(d - 10, 1), True)
    assert geo.check_buffer(0.003, 30.005, line, 100, 10)[1] is False
    assert geo.parse_points("-0.61, 30.65\n-0.62 30.66") == [[-0.61, 30.65], [-0.62, 30.66]]
    assert geo.points_from_geojson({"type": "Feature", "geometry": {"type": "LineString", "coordinates": [[30.6, -0.6], [30.7, -0.7]]}})[0] == [-0.6, 30.6]


def test_ai_reply_parser():
    ok = ai.parse_reply('Sure: {"category":"sand_mining","confidence":0.77,"summary":"x","flags":["poor_quality","bogus"]}', "p")
    assert (ok.status, ok.category, ok.confidence, ok.flags) == ("done", "sand_mining", 0.77, ["poor_quality"])
    assert ai.parse_reply("no json", "p").status == "failed"
    assert ai.parse_reply('{"category":"unicorn","confidence":1}', "p").status == "failed"


def _r(**kw):
    base = dict(ai_status="done", ai_category="construction", ai_confidence=0.9, ai_flags=[], in_buffer=True,
                category_reported=None, category="other")
    return Report(**{**base, **kw})


def test_triage_levels():
    r = _r(); triage.apply(r)
    assert (r.triage, r.category, r.priority) == ("screened", "construction", "urgent")
    r = _r(ai_confidence=0.6); triage.apply(r)
    assert r.triage == "needs_review"
    r = _r(ai_confidence=0.3); triage.apply(r)
    assert r.triage == "human_review" and "low_confidence" in r.triage_reasons
    r = _r(ai_flags=["screenshot_or_edited"]); triage.apply(r)
    assert r.triage == "human_review"
    r = _r(category_reported="grazing"); triage.apply(r)
    assert r.triage == "human_review" and r.category == "grazing"
    r = _r(ai_status="unavailable", ai_confidence=None); triage.apply(r)
    assert r.triage == "human_review" and "ai_unavailable" in r.triage_reasons


def test_anonymous_report_is_idempotent_and_screened(client, vision):
    r, payload = send_report(client)
    assert r.status_code == 201, r.text
    code = r.json()["report"]["tracking_code"]
    again = client.post("/api/v1/reports", data={"payload": json.dumps(payload)},
                        files={"photo": ("p.jpg", photo_bytes(), "image/jpeg")})
    assert again.json()["duplicate"] is True and again.json()["report"]["tracking_code"] == code

    tracked = client.post("/api/v1/reports/track", json={"codes": [code]}).json()["reports"][0]
    assert tracked["status"] == "under_review" and tracked["in_buffer"] is True
    assert tracked["ai_category"] == "construction"

    staff = login(client, "review@ecoguard.demo")
    row = next(c for c in client.get("/api/v1/cases", headers=staff).json()["cases"] if c["tracking_code"] == code)
    assert row["triage"] == "screened" and row["priority"] == "urgent" and row["reporter"] == "anonymous"


def test_without_ai_key_goes_to_human_review(client):
    r, _ = send_report(client)
    code = r.json()["report"]["tracking_code"]
    staff = login(client, "review@ecoguard.demo")
    row = next(c for c in client.get("/api/v1/cases", headers=staff).json()["cases"] if c["tracking_code"] == code)
    assert row["ai_status"] == "unavailable" and row["triage"] == "human_review"


def test_bad_photo_rejected(client):
    r = client.post("/api/v1/reports", data={"payload": json.dumps(
        {"id": "a" * 32, "lat": 0, "lng": 30, "captured_at": "2026-11-13T09:00:00Z"})},
        files={"photo": ("p.jpg", b"not an image", "image/jpeg")})
    assert r.status_code == 422


def test_full_case_lifecycle_rewards_and_claiming(client, vision):
    # Reporter leaves only a phone number, then signs up later with the same number.
    r, _ = send_report(client, contact_phone="0772 123 456")
    report = r.json()["report"]
    reviewer, supervisor = login(client, "review@ecoguard.demo"), login(client, "supervisor@ecoguard.demo")
    field = login(client, "field@ecoguard.demo")
    cid = report["id"]

    assert client.post(f"/api/v1/cases/{cid}/resolve", json={"note": "too early"}, headers=supervisor).status_code == 409
    assert client.post(f"/api/v1/cases/{cid}/review", json={"decision": "accept"}, headers=field).status_code == 403
    assert client.post(f"/api/v1/cases/{cid}/review", json={"decision": "accept"}, headers=reviewer).json()["status"] == "accepted"

    officers = client.get("/api/v1/officers", headers=supervisor).json()["officers"]
    officer = next(o for o in officers if o["role"] == "field_officer")
    assert client.post(f"/api/v1/cases/{cid}/assign", json={"officer_id": officer["id"]}, headers=supervisor).json()["status"] == "assigned"
    assert any(c["id"] == cid for c in client.get("/api/v1/cases", headers=field).json()["cases"])

    v = client.post(f"/api/v1/cases/{cid}/verify", data={"confirmed": "true", "note": "Foundation trench found."},
                    files={"photo": ("f.jpg", photo_bytes(), "image/jpeg")}, headers=field)
    assert v.status_code == 200 and v.json()["status"] == "field_verified"
    client.post(f"/api/v1/cases/{cid}/enforcement", json={"kind": "warning", "note": "Verbal warning"}, headers=supervisor)
    done = client.post(f"/api/v1/cases/{cid}/resolve", json={"note": "Structure removed."}, headers=supervisor).json()
    assert done["status"] == "resolved" and done["actions"][0]["kind"] == "warning"

    pack = client.get(f"/api/v1/cases/{cid}/evidence-pack", headers=supervisor).json()
    assert all(e["file_intact"] for e in pack["case"]["evidence"]) and len(pack["audit_trail"]) >= 5
    assert "contact_phone" not in json.dumps(pack) and "772123456" not in json.dumps(pack)

    # Typing the number is not enough: reports are attached only after the SMS code is confirmed.
    reg = client.post("/api/v1/auth/register", json={"name": "Kato", "identifier": "+256772123456", "password": "secret12"})
    assert reg.status_code == 201 and reg.json()["claimed_reports"] == 0 and reg.json()["user"]["contact_verified"] is False
    me = {"Authorization": f"Bearer {reg.json()['access_token']}"}
    sent = client.post("/api/v1/auth/verify/request", headers=me).json()
    assert sent["sent_to"].endswith("456") and "772123" not in sent["sent_to"]
    assert client.post("/api/v1/auth/verify/request", headers=me).status_code == 429
    assert client.post("/api/v1/auth/verify/confirm", headers=me, json={"code": "000000"}).status_code == 400
    ok = client.post("/api/v1/auth/verify/confirm", headers=me, json={"code": sent["dev_code"]})
    assert ok.status_code == 200 and ok.json()["claimed_reports"] == 1 and ok.json()["user"]["contact_verified"] is True
    assert ok.json()["points"] == 5 + 20 + 50 + 25
    assert client.get("/api/v1/reports/mine", headers=me).json()["reports"][0]["points"] == 100
    assert client.get(f"/api/v1/media/{pack['case']['evidence'][0]['id']}?thumb=1", headers=me).status_code == 200
    assert client.get(f"/api/v1/media/{pack['case']['evidence'][0]['id']}").status_code == 404

    # Wallet: redeem, then an admin rejects and the points come back.
    admin = login(client, "admin@ecoguard.demo")
    made = client.post("/api/v1/admin/rewards", headers=admin, json={
        "title": "Test voucher", "kind": "voucher", "cost_points": 60, "stock": 1}).json()
    red = client.post(f"/api/v1/rewards/{made['id']}/redeem", headers=me)
    assert red.status_code == 201 and red.json()["balance"] == 40
    assert client.post(f"/api/v1/rewards/{made['id']}/redeem", headers=me).status_code == 409
    rid = red.json()["redemption"]["id"]
    client.post(f"/api/v1/admin/redemptions/{rid}/decide", json={"approve": False}, headers=admin)
    assert client.get("/api/v1/wallet", headers=me).json()["balance"] == 100
    inbox = client.get("/api/v1/messages", headers=me).json()["messages"]
    assert any(m["title"] == "Reward update" for m in inbox)


def test_rbac_and_single_entry(client):
    reporter = login(client, "citizen@ecoguard.demo")
    assert client.get("/api/v1/cases", headers=reporter).status_code == 403
    assert client.get("/api/v1/admin/users", headers=login(client, "supervisor@ecoguard.demo")).status_code == 403
    assert client.get("/api/v1/admin/users").status_code == 401
    me = client.get("/api/v1/auth/me", headers=login(client, "admin@ecoguard.demo")).json()
    assert "audit.purge" in me["user"]["permissions"]


def test_bootstrap_etag_broadcast_and_ads(client):
    admin = login(client, "admin@ecoguard.demo")
    first = client.get("/api/v1/bootstrap")
    assert first.status_code == 200 and first.json()["boundary"]["buffer_m"] == 100
    assert client.get("/api/v1/bootstrap", headers={"If-None-Match": first.headers["ETag"]}).status_code == 304
    sent = client.post("/api/v1/admin/messages", headers=admin, json={
        "title": "Clean-up Saturday", "body": "Join us at Katete bridge.", "audience": "reporters"})
    assert sent.status_code == 201
    assert any(m["title"] == "Clean-up Saturday" for m in client.get("/api/v1/bootstrap").json()["messages"])
    staff_view = client.get("/api/v1/messages", headers=login(client, "field@ecoguard.demo")).json()["messages"]
    assert all(m["title"] != "Clean-up Saturday" for m in staff_view)
    ad = client.get("/api/v1/bootstrap").json()["ads"][0]
    assert client.post(f"/api/v1/ads/{ad['id']}/event", json={"type": "click"}).status_code == 204
    assert client.get("/api/v1/admin/ads", headers=admin).json()["ads"][0]["clicks"] >= 1


def test_boundary_from_google_maps_points(client):
    admin = login(client, "admin@ecoguard.demo")
    original = client.get("/api/v1/admin/boundary", headers=admin).json()["boundary"]
    text = "\n".join(f"{p[0]}, {p[1]}" for p in original["points"])
    r = client.put("/api/v1/admin/boundary", headers=admin, json={"points_text": text, "buffer_m": 100,
                                                                 "half_width_m": 12, "source": "Google Maps trace"})
    assert r.status_code == 200 and r.json()["boundary"]["half_width_m"] == 12
    assert client.put("/api/v1/admin/boundary", headers=admin, json={"points_text": "1,2"}).status_code == 422
    far, _ = send_report(client, near_river=False)
    assert far.json()["report"]["in_buffer"] is False


def test_audit_trail_export_verify_and_purge(client):
    admin = login(client, "admin@ecoguard.demo")
    logs = client.get("/api/v1/admin/audit?limit=5", headers=admin).json()
    assert logs["total"] > 10 and logs["logs"][0]["action"]
    assert client.get("/api/v1/admin/audit/verify", headers=admin).json()["intact"] is True
    assert "action" in client.get("/api/v1/admin/audit/export", headers=admin).text.splitlines()[0]
    assert client.post("/api/v1/admin/audit/purge", headers=admin, json={"older_than_days": 5}).status_code == 422
    purge = client.post("/api/v1/admin/audit/purge", headers=admin, json={"older_than_days": 90})
    assert purge.status_code == 200 and purge.json()["deleted"] == 0
    assert client.get("/api/v1/admin/audit?action=audit.purge", headers=admin).json()["total"] == 1
    assert client.post("/api/v1/admin/audit/purge", json={"older_than_days": 90},
                       headers=login(client, "supervisor@ecoguard.demo")).status_code == 403


def test_stats_and_user_admin(client):
    stats = client.get("/api/v1/stats/overview", headers=login(client, "supervisor@ecoguard.demo")).json()
    assert stats["total"] >= 12 and stats["by_month"] and "construction" in stats["by_category"]
    admin = login(client, "admin@ecoguard.demo")
    made = client.post("/api/v1/admin/users", headers=admin, json={
        "name": "New Officer", "identifier": "new.officer@mbarara.example", "password": "longenough1", "role": "field_officer"})
    assert made.status_code == 201
    off = client.patch(f"/api/v1/admin/users/{made.json()['id']}", headers=admin, json={"is_active": False})
    assert off.json()["is_active"] is False
    blocked = client.post("/api/v1/auth/login", json={"identifier": "new.officer@mbarara.example", "password": "longenough1"})
    assert blocked.status_code == 403


def test_device_proof_claims_without_verification(client):
    """A phone can always claim the reports it sent itself, by presenting their codes."""
    r, payload = send_report(client, device_id="phone-A")
    code = r.json()["report"]["tracking_code"]
    thief = client.post("/api/v1/auth/register", json={"name": "Other", "identifier": "other@example.org", "password": "secret12",
                                                      "claim_codes": [code], "device_id": "phone-B"})
    assert thief.json()["claimed_reports"] == 0
    owner = client.post("/api/v1/auth/register", json={"name": "Owner", "identifier": "owner@example.org", "password": "secret12",
                                                      "claim_codes": [code], "device_id": "phone-A"})
    assert owner.json()["claimed_reports"] == 1


def test_password_reset_by_code(client):
    client.post("/api/v1/auth/register", json={"name": "Reset Me", "identifier": "0701000222", "password": "oldpass1"})
    unknown = client.post("/api/v1/auth/password/forgot", json={"identifier": "0709999999"})
    assert unknown.status_code == 200 and "dev_code" not in unknown.json()  # same answer, no account leak
    sent = client.post("/api/v1/auth/password/forgot", json={"identifier": "0701000222"}).json()
    bad = client.post("/api/v1/auth/password/reset", json={"identifier": "0701000222", "code": "111111", "new_password": "newpass1"})
    assert bad.status_code == 400
    good = client.post("/api/v1/auth/password/reset", json={"identifier": "0701000222", "code": sent["dev_code"], "new_password": "newpass1"})
    assert good.status_code == 200
    assert client.post("/api/v1/auth/login", json={"identifier": "0701000222", "password": "oldpass1"}).status_code == 401
    assert client.post("/api/v1/auth/login", json={"identifier": "+256701000222", "password": "newpass1"}).status_code == 200
    # a used code cannot be replayed
    again = client.post("/api/v1/auth/password/reset", json={"identifier": "0701000222", "code": sent["dev_code"], "new_password": "x" * 8})
    assert again.status_code == 400


def test_push_reaches_the_right_phones(client):
    from app.services import notify

    class FakePush:
        live, background = True, False
        def __init__(self): self.sent = []
        def send(self, tokens, title, body):
            self.sent.append((sorted(tokens), title))
            return [t for t in tokens if t == "dead-token-1"]

    fake = FakePush()
    notify.set_gateway(fake)
    try:
        field = login(client, "field@ecoguard.demo")
        client.post("/api/v1/devices", json={"token": "resident-token-1", "device_id": "d1"})
        client.post("/api/v1/devices", json={"token": "dead-token-1", "device_id": "d2"})
        client.post("/api/v1/devices", json={"token": "officer-token-1", "device_id": "d3"}, headers=field)
        admin = login(client, "admin@ecoguard.demo")
        client.post("/api/v1/admin/messages", headers=admin, json={"title": "For residents", "body": "Hello there", "audience": "reporters"})
        assert fake.sent[-1] == (["dead-token-1", "resident-token-1"], "For residents")
        client.post("/api/v1/admin/messages", headers=admin, json={"title": "For officers", "body": "Briefing at 9", "audience": "staff"})
        assert fake.sent[-1] == (["officer-token-1"], "For officers")
        # the dead token was removed after the first send
        client.post("/api/v1/admin/messages", headers=admin, json={"title": "Everyone", "body": "Hello all", "audience": "all"})
        assert fake.sent[-1] == (["officer-token-1", "resident-token-1"], "Everyone")
    finally:
        notify.set_gateway(None)
