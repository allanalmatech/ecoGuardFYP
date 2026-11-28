"""EcoGuard API. Run with: uvicorn app.main:app --reload"""
import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware

from .config import get_settings
from .db import Base, SessionLocal, engine
from .routers import admin, auth, cases, content, releases, reports
from .seed import seed_demo, seed_reference

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")


@asynccontextmanager
async def lifespan(_: FastAPI):
    settings = get_settings()
    if settings.env == "production" and settings.secret_key.startswith("dev-only"):
        raise RuntimeError("Set ECOGUARD_SECRET_KEY before running in production.")
    Base.metadata.create_all(engine)
    with SessionLocal() as db:
        seed_reference(db)
        if settings.seed_demo:
            seed_demo(db)
    yield


app = FastAPI(title="EcoGuard API", version="1.0.0", lifespan=lifespan)
app.add_middleware(GZipMiddleware, minimum_size=600)
app.add_middleware(
    CORSMiddleware, allow_origins=[o.strip() for o in get_settings().cors_origins.split(",") if o.strip()],
    allow_methods=["*"], allow_headers=["*"], expose_headers=["ETag"],
)

for module in (auth, reports, cases, content, admin, releases):
    app.include_router(module.router, prefix="/api/v1")


@app.get("/health")
def health():
    return {"status": "ok"}
