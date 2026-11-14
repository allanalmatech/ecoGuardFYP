"""Evidence files: stored once, hashed on arrival, never rewritten."""
import hashlib
import io
from pathlib import Path

from fastapi import HTTPException, UploadFile
from PIL import Image, ImageOps, UnidentifiedImageError

from ..config import get_settings
from ..models import Evidence, new_id

IMAGE_MIMES = {"image/jpeg", "image/png", "image/webp"}
AUDIO_MIMES = {"audio/mp4", "audio/aac", "audio/m4a", "audio/x-m4a", "audio/mpeg", "audio/ogg", "audio/webm", "audio/wav"}
_EXT = {"image/jpeg": "jpg", "image/png": "png", "image/webp": "webp"}


def media_root() -> Path:
    root = Path(get_settings().media_dir)
    root.mkdir(parents=True, exist_ok=True)
    return root


def _sniff_image(data: bytes) -> str:
    try:
        with Image.open(io.BytesIO(data)) as img:
            img.verify()
            return Image.MIME.get(img.format, "")
    except (UnidentifiedImageError, OSError) as exc:
        raise HTTPException(422, "The photo could not be read. Take it again.") from exc


def _thumbnail(data: bytes) -> bytes:
    with Image.open(io.BytesIO(data)) as img:
        img = ImageOps.exif_transpose(img).convert("RGB")
        img.thumbnail((480, 480))
        out = io.BytesIO()
        img.save(out, "JPEG", quality=70, optimize=True)
        return out.getvalue()


async def store(upload: UploadFile, report_id: str, kind: str, client_sha256: str | None, uploaded_by: str | None) -> tuple[Evidence, bytes]:
    s = get_settings()
    data = await upload.read()
    is_image = kind in ("photo", "field_photo")
    limit = (s.max_photo_mb if is_image else s.max_voice_mb) * 1024 * 1024
    if not data:
        raise HTTPException(422, "The file is empty.")
    if len(data) > limit:
        raise HTTPException(413, "The file is too large.")

    if is_image:
        mime = _sniff_image(data)
        if mime not in IMAGE_MIMES:
            raise HTTPException(415, "Photos must be JPEG, PNG or WebP.")
        ext = _EXT[mime]
    else:
        mime = (upload.content_type or "").split(";")[0]
        if mime not in AUDIO_MIMES:
            raise HTTPException(415, "Unsupported voice note format.")
        ext = "m4a" if "mp4" in mime or "m4a" in mime or "aac" in mime else mime.split("/")[1]

    folder = media_root() / report_id
    folder.mkdir(parents=True, exist_ok=True)
    evidence_id = new_id()
    path = folder / f"{evidence_id}.{ext}"
    path.write_bytes(data)
    thumb_rel = None
    if is_image:
        thumb = folder / f"{evidence_id}_thumb.jpg"
        thumb.write_bytes(_thumbnail(data))
        thumb_rel = str(thumb.relative_to(media_root()))

    evidence = Evidence(
        id=evidence_id, report_id=report_id, kind=kind, path=str(path.relative_to(media_root())),
        thumb_path=thumb_rel, mime=mime, size=len(data), sha256=hashlib.sha256(data).hexdigest(),
        client_sha256=(client_sha256 or "").lower() or None, uploaded_by=uploaded_by,
    )
    return evidence, data


def verify(evidence: Evidence) -> bool:
    """True when the file on disk still matches the hash taken at upload."""
    path = media_root() / evidence.path
    return path.exists() and hashlib.sha256(path.read_bytes()).hexdigest() == evidence.sha256
