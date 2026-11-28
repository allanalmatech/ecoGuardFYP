"""Public metadata for the latest signed mobile release."""
import json
from pathlib import Path

from fastapi import APIRouter

from ..config import get_settings

router = APIRouter(prefix="/releases", tags=["releases"])


@router.get("/latest")
def latest_release():
    path = Path(get_settings().release_manifest)
    if not path.is_file():
        return {"available": False}
    try:
        manifest = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {"available": False}
    if not isinstance(manifest, dict) or not manifest.get("url"):
        return {"available": False}
    return {"available": True, **manifest}
