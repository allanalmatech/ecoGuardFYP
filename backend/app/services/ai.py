"""Vision screening.

`VisionClassifier` is the seam: the rest of the system only sees `Screening`.
The shipped implementation calls a hosted vision model. With no API key the
`NullClassifier` is used and every report goes to human review; nothing is faked.
"""
import base64
import json
import logging
from dataclasses import dataclass, field
from typing import Protocol

import httpx
from sqlalchemy.orm import Session

from .. import settings_store
from ..config import get_settings

log = logging.getLogger("ecoguard.ai")

CATEGORIES = {
    "construction": "Building or construction (walls, foundations, bricks, sand heaps, structures going up)",
    "cultivation": "Crop growing or garden plots on the river bank or wetland",
    "sand_mining": "Sand, clay or stone extraction from the river or its banks",
    "grazing": "Livestock grazing or watering at the river",
    "wastewater": "Waste water, sewage or effluent flowing into the river",
    "waste_dumping": "Rubbish, plastic or solid waste dumped on the bank or in the water",
    "vegetation_clearing": "Cutting or burning of trees, papyrus or bank vegetation",
    "other": "An environmental concern that fits none of the above",
    "none": "No environmental concern visible",
}
FLAGS = ("not_environmental", "poor_quality", "faces_visible", "screenshot_or_edited", "indoor_scene")


@dataclass
class Screening:
    status: str  # done | unavailable | failed
    category: str | None = None
    confidence: float | None = None
    summary: str | None = None
    flags: list[str] = field(default_factory=list)
    provider: str | None = None


class VisionClassifier(Protocol):
    def classify(self, image: bytes, mime: str, hint: str) -> Screening: ...


class NullClassifier:
    def classify(self, image: bytes, mime: str, hint: str) -> Screening:
        return Screening(status="unavailable", provider="none")


_PROMPT = """You screen photos sent by residents near River Rwizi in Mbarara, Uganda, who are \
reporting possible damage to the river's protected bank. Look at the photo and decide what activity \
it shows. Your answer is advisory; an environment officer makes every decision.

Categories:
{categories}

Flags (use any that apply): {flags}

Reply with one JSON object only, no other text:
{{"category": "<one category key>", "confidence": <0.0 to 1.0>, \
"summary": "<one or two plain sentences describing what is visible>", "flags": ["<flag>", ...]}}

Be honest about uncertainty: if the photo is dark, blurred or ambiguous, lower the confidence. \
Do not guess who is responsible and do not describe any person's identity.{hint}"""


def build_prompt(hint: str) -> str:
    cats = "\n".join(f"- {k}: {v}" for k, v in CATEGORIES.items())
    extra = f'\n\nThe reporter wrote: "{hint[:400]}"' if hint else ""
    return _PROMPT.format(categories=cats, flags=", ".join(FLAGS), hint=extra)


def parse_reply(text: str, provider: str) -> Screening:
    """Tolerant parser: the model is asked for bare JSON but may wrap it."""
    start, end = text.find("{"), text.rfind("}")
    if start < 0 or end <= start:
        return Screening(status="failed", provider=provider)
    try:
        data = json.loads(text[start:end + 1])
        category = str(data.get("category", "")).strip().lower()
        if category not in CATEGORIES:
            return Screening(status="failed", provider=provider)
        confidence = max(0.0, min(1.0, float(data.get("confidence", 0))))
        flags = [f for f in data.get("flags", []) if f in FLAGS]
        return Screening("done", category, round(confidence, 3), str(data.get("summary", ""))[:600], flags, provider)
    except (ValueError, TypeError):
        return Screening(status="failed", provider=provider)


class AnthropicVision:
    URL = "https://api.anthropic.com/v1/messages"

    def __init__(self, api_key: str, model: str, timeout: float):
        self.api_key, self.model, self.timeout = api_key, model, timeout

    def classify(self, image: bytes, mime: str, hint: str) -> Screening:
        provider = f"anthropic:{self.model}"
        body = {
            "model": self.model,
            "max_tokens": 400,
            "messages": [{
                "role": "user",
                "content": [
                    {"type": "image", "source": {"type": "base64", "media_type": mime,
                                                 "data": base64.b64encode(image).decode()}},
                    {"type": "text", "text": build_prompt(hint)},
                ],
            }],
        }
        headers = {"x-api-key": self.api_key, "anthropic-version": "2023-06-01", "content-type": "application/json"}
        try:
            reply = httpx.post(self.URL, json=body, headers=headers, timeout=self.timeout)
            reply.raise_for_status()
            text = "".join(b.get("text", "") for b in reply.json().get("content", []) if b.get("type") == "text")
            return parse_reply(text, provider)
        except (httpx.HTTPError, ValueError) as exc:
            log.warning("Vision screening failed: %s", exc)
            return Screening(status="failed", provider=provider)


_override: VisionClassifier | None = None


def set_classifier(classifier: VisionClassifier | None) -> None:
    """Used by tests and by deployments that plug in their own model."""
    global _override
    _override = classifier


def get_classifier(db: Session | None = None) -> VisionClassifier:
    if _override is not None:
        return _override
    if db is None:
        from ..db import SessionLocal
        with SessionLocal() as session:
            return _classifier_for(settings_store.ai_config(session))
    return _classifier_for(settings_store.ai_config(db))


def _classifier_for(config: dict) -> VisionClassifier:
    s = get_settings()
    if config["provider"] == "anthropic" and config["api_key"]:
        return AnthropicVision(config["api_key"], config["model"], s.ai_timeout_seconds)
    return NullClassifier()
