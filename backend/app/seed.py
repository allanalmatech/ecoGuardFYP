"""First-run data: a provisional river line, the reward catalogue and (optionally) demo accounts.

Demo cases are clearly labelled as samples. Nothing here describes a real enforcement outcome.
"""
import hashlib
import io
import random
from datetime import timedelta

from PIL import Image, ImageDraw
from sqlalchemy import select
from sqlalchemy.orm import Session

from . import audit, workflow
from .models import Ad, Boundary, Evidence, Message, Report, Reward, User, new_id, now
from .security import hash_password
from .services import geo, media, rewards, triage
from .routers.reports import new_tracking_code

# Provisional trace of River Rwizi through Mbarara City. Replace it from the portal
# (Settings > River boundary) with points copied from Google Maps and validated by officers.
PROVISIONAL_RWIZI = [
    [-0.6068, 30.6025], [-0.6112, 30.6128], [-0.6149, 30.6236], [-0.6187, 30.6331],
    [-0.6206, 30.6428], [-0.6189, 30.6522], [-0.6201, 30.6604], [-0.6238, 30.6689],
    [-0.6262, 30.6791], [-0.6247, 30.6893], [-0.6229, 30.6990],
]

DEMO_PASSWORD = "Demo@1234"
DEMO_USERS = [
    ("Amanya Grace", "citizen@ecoguard.demo", "reporter", None),
    ("Byaruhanga Peter", "field@ecoguard.demo", "field_officer", "Mbarara City Council"),
    ("Kyomugisha Ruth", "review@ecoguard.demo", "review_officer", "Mbarara City Council"),
    ("Tumwine Daniel", "supervisor@ecoguard.demo", "supervisor", "Mbarara City Council"),
    ("Natukunda Sarah", "admin@ecoguard.demo", "admin", "EcoGuard"),
]

REWARDS = [
    ("Shopping voucher UGX 10,000", "Spend at a partner supermarket in Mbarara.", "voucher", "Partner supermarket", 400, 50),
    ("Airtime UGX 5,000", "Sent to the phone number on your account.", "voucher", "Mobile network", 200, 200),
    ("Solar reading lamp", "Rechargeable lamp, about 6 hours of light per charge.", "green_tech", "Green technology partner", 900, 20),
    ("Energy-saving cook stove", "Uses roughly half the charcoal of an open stove.", "green_tech", "Green technology partner", 1500, 10),
    ("10 bamboo seedlings", "For planting along the river bank with your village.", "green_tech", "City natural resources office", 250, 100),
]

# (category, AI confidence or None, flags, offset from river in metres, status path, days ago)
SAMPLE_CASES = [
    ("construction", 0.93, [], 35, ["under_review"], 0),
    ("construction", 0.88, [], 60, ["under_review", "accepted", "assigned"], 2),
    ("sand_mining", 0.81, [], 15, ["under_review", "accepted", "assigned", "field_verified"], 5),
    ("waste_dumping", 0.64, [], 80, ["under_review"], 1),
    ("cultivation", 0.71, ["poor_quality"], 45, ["under_review"], 1),
    ("grazing", 0.42, [], 20, ["under_review"], 3),
    ("wastewater", 0.90, [], 10, ["under_review", "accepted", "assigned", "field_verified", "resolved"], 21),
    ("construction", 0.35, ["screenshot_or_edited"], 55, ["under_review", "rejected"], 9),
    ("vegetation_clearing", 0.77, [], 260, ["under_review"], 4),
    ("waste_dumping", 0.86, [], 30, ["under_review", "accepted"], 6),
    ("cultivation", 0.83, [], 70, ["under_review", "accepted", "assigned", "field_verified", "resolved"], 40),
    ("construction", None, [], 25, ["under_review"], 0),
]

_TINTS = {"construction": (164, 108, 74), "cultivation": (92, 140, 70), "sand_mining": (196, 170, 120),
          "grazing": (120, 150, 96), "wastewater": (86, 104, 110), "waste_dumping": (128, 118, 104),
          "vegetation_clearing": (70, 110, 76)}


def _placeholder(category: str, code: str) -> bytes:
    """A plain labelled card. Sample cases must never pass for real photographs."""
    img = Image.new("RGB", (960, 720), _TINTS.get(category, (110, 120, 110)))
    draw = ImageDraw.Draw(img)
    draw.rectangle([40, 40, 920, 680], outline=(255, 255, 255), width=3)
    draw.text((70, 70), f"SAMPLE EVIDENCE\n{category.replace('_', ' ')}\n{code}", fill=(255, 255, 255))
    out = io.BytesIO()
    img.save(out, "JPEG", quality=70)
    return out.getvalue()


def _offset(point: list[float], metres: float, rng: random.Random) -> tuple[float, float]:
    north = metres / 111_320 * rng.choice((-1, 1))
    return point[0] + north, point[1] + rng.uniform(-0.0004, 0.0004)


def seed_reference(db: Session) -> None:
    if db.scalar(select(Boundary).limit(1)) is None:
        db.add(Boundary(name="River Rwizi (provisional trace)", points=PROVISIONAL_RWIZI, buffer_m=100,
                        half_width_m=10, source="Approximate line for development. Not validated.", validated=False))
    if db.scalar(select(Reward).limit(1)) is None:
        for title, desc, kind, partner, cost, stock in REWARDS:
            db.add(Reward(title=title, description=desc, kind=kind, partner=partner, cost_points=cost, stock=stock))
    db.commit()


def seed_demo(db: Session) -> None:
    if db.scalar(select(User).limit(1)) is not None:
        return
    rng = random.Random(1992)
    users = {}
    for name, email, role, org in DEMO_USERS:
        users[role] = User(name=name, email=email, role=role, organisation=org, contact_verified=True,
                           password_hash=hash_password(DEMO_PASSWORD))
        db.add(users[role])
    db.flush()

    for i, (category, confidence, flags, metres, path, days) in enumerate(SAMPLE_CASES):
        lat, lng = _offset(PROVISIONAL_RWIZI[1 + i % 9], metres, rng)
        when = now() - timedelta(days=days, hours=rng.randint(1, 9))
        report = Report(
            id=new_id(), tracking_code=new_tracking_code(), category_reported=category if i % 3 else None,
            category=category, description="Sample case for demonstration." if i % 2 else "",
            lat=lat, lng=lng, accuracy_m=rng.choice([6, 9, 14, 22]), captured_at=when, received_at=when,
            reporter_id=users["reporter"].id if i % 4 == 0 else None,
            contact_phone="+256700000001" if i % 4 == 1 else None,
            ai_status="done" if confidence is not None else "unavailable", ai_category=category if confidence else None,
            ai_confidence=confidence, ai_flags=flags, ai_provider="sample-data",
            ai_summary=f"Sample screening note: photo appears to show {category.replace('_', ' ')}." if confidence else None,
        )
        report.buffer_distance_m, report.in_buffer = geo.check_buffer(lat, lng, PROVISIONAL_RWIZI, 100, 10)
        triage.apply(report)
        db.add(report)
        data = _placeholder(category, report.tracking_code)
        folder = media.media_root() / report.id
        folder.mkdir(parents=True, exist_ok=True)
        eid = new_id()
        (folder / f"{eid}.jpg").write_bytes(data)
        (folder / f"{eid}_thumb.jpg").write_bytes(data)
        db.add(Evidence(id=eid, report_id=report.id, kind="photo", path=f"{report.id}/{eid}.jpg",
                        thumb_path=f"{report.id}/{eid}_thumb.jpg", mime="image/jpeg", size=len(data),
                        sha256=hashlib.sha256(data).hexdigest()))
        workflow.add_event(db, report, "submitted", "Report received.")
        db.flush()
        rewards.settle(db, report)
        for status in path:
            actor = {"accepted": users["review_officer"], "rejected": users["review_officer"],
                     "assigned": users["supervisor"], "field_verified": users["field_officer"],
                     "resolved": users["supervisor"]}.get(status)
            if status == "assigned":
                report.assigned_to = users["field_officer"].id
            workflow.move(db, report, status, actor=actor, note="Sample workflow step.")
            db.flush()

    db.add(Message(kind="news", title="Welcome to EcoGuard", audience="all", created_by=users["admin"].id,
                   body="See something harming River Rwizi? Take a photo and send it. You do not need an account."))
    db.add(Message(kind="alert", title="Rainy season notice", audience="reporters", created_by=users["admin"].id,
                   body="River levels are high. Keep a safe distance from the bank when taking photos."))
    db.add(Ad(sponsor="Sample sponsor", title="Solar lamps for riverside homes",
              body="Sample sponsored message. Sponsors help keep EcoGuard free for communities.",
              cta_label="Learn more", cta_url="https://example.org", placement="home", fee_ugx=250000))
    audit.record(db, "system.seed", actor_label="system", detail={"demo": True})
    db.commit()
