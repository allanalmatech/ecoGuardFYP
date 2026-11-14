"""Decides how much human attention a screened report needs. Advisory only."""
from ..models import Report

DEFAULT_THRESHOLDS = {"auto_pass": 0.80, "review": 0.50}
BLOCKING_FLAGS = {"not_environmental", "screenshot_or_edited", "indoor_scene"}
URGENT_CATEGORIES = {"construction", "sand_mining", "wastewater"}


def apply(report: Report, thresholds: dict | None = None) -> None:
    """Sets `triage`, `triage_reasons`, `category` and `priority` on the report.

    screened      AI is confident and nothing looks off: ready for a quick officer check
    needs_review  AI is unsure: an officer should look closely
    human_review  AI flagged the photo, disagrees with the reporter, found nothing, or could not run
    """
    t = {**DEFAULT_THRESHOLDS, **(thresholds or {})}
    reasons: list[str] = []

    if report.ai_status != "done" or report.ai_confidence is None:
        reasons.append("ai_unavailable")
        triage = "human_review"
    else:
        flags = set(report.ai_flags or [])
        if flags & BLOCKING_FLAGS:
            reasons += sorted(flags & BLOCKING_FLAGS)
        if report.ai_category == "none":
            reasons.append("no_concern_detected")
        if report.category_reported and report.ai_category not in (report.category_reported, "none"):
            reasons.append("differs_from_reporter")
        if "poor_quality" in flags:
            reasons.append("poor_quality")
        if report.ai_confidence < t["review"]:
            reasons.append("low_confidence")

        if reasons and reasons != ["poor_quality"]:
            triage = "human_review"
        elif report.ai_confidence >= t["auto_pass"] and not reasons:
            triage = "screened"
        else:
            triage = "needs_review"
            if not reasons:
                reasons.append("medium_confidence")

    if report.in_buffer is False:
        reasons.append("outside_buffer")
    elif report.in_buffer is None:
        reasons.append("buffer_unknown")

    # The reporter's own choice wins until an officer overrides; AI fills the gap.
    if report.category_reported:
        report.category = report.category_reported
    elif report.ai_status == "done" and report.ai_category not in (None, "none"):
        report.category = report.ai_category

    report.triage = triage
    report.triage_reasons = reasons
    report.priority = "urgent" if (report.in_buffer and report.category in URGENT_CATEGORIES) else "normal"
