"""The card shop's public endpoints, for learnfromdata.ai/talivo (no client key, no App Check).

GET /shop: the sets and how many can be bought; GET /shop/languages: the app's languages, for
the waitlist's picker; GET /shop/packs: the app's packs (A1.1, A1.2, ...);
POST /shop/checkout: a Stripe Checkout page for one or more sets;
POST /shop/waitlist; GET /shop/orders/{session_id}: the thank-you page; POST /shop/webhook: Stripe.
"""
from __future__ import annotations

import logging
from dataclasses import asdict

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel, EmailStr, Field
from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import get_session
from app.models.language import Language
from app.services.language_availability_service import get_enabled_language_codes
from app.services.shop import catalog, stripe_api, webhook

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/shop", tags=["shop"])


class CheckoutItem(BaseModel):
    sku: str = Field(max_length=64)
    quantity: int = 1


class CheckoutRequest(BaseModel):
    """``items``: the sets and how many of each; ``sku`` and ``quantity``: one set (older pages)."""

    items: list[CheckoutItem] = Field(default_factory=list, max_length=20)
    sku: str | None = Field(default=None, max_length=64)
    quantity: int = 1


class WaitlistRequest(BaseModel):
    email: EmailStr
    wish: str = Field(default="", max_length=120)
    honeypot: str | None = None


def _raise(exc: catalog.ShopError) -> None:
    raise HTTPException(status_code=exc.status, detail={"code": exc.code, "message": exc.message}) from exc


@router.get("")
def list_sets(session: Session = Depends(get_session)) -> dict:
    return {"enabled": catalog.enabled(), "sets": [asdict(p) for p in catalog.catalog(session)]}


@router.get("/languages")
def languages(session: Session = Depends(get_session)) -> dict:
    """The languages the app offers (living, ancient, fictional), A to Z."""
    enabled = get_enabled_language_codes(session)
    rows = session.exec(select(Language).order_by(Language.name)).all()
    return {
        "languages": [
            {"code": lang.code, "name": lang.name, "category": (lang.category or "living").lower()}
            for lang in rows
            if lang.code in enabled
        ]
    }


@router.get("/packs")
def packs(session: Session = Depends(get_session)) -> dict:
    """The app's vocab packs in level order: what a printed set can be."""
    return {"packs": catalog.app_packs(session)}


@router.post("/checkout")
def checkout(body: CheckoutRequest, session: Session = Depends(get_session)) -> dict:
    items = [(i.sku.strip(), i.quantity) for i in body.items]
    if not items and body.sku:
        items = [(body.sku.strip(), body.quantity)]
    try:
        return {"url": catalog.start_checkout(session, items)}
    except catalog.ShopError as exc:
        _raise(exc)


@router.post("/waitlist")
def waitlist(body: WaitlistRequest, session: Session = Depends(get_session)) -> dict:
    if not (body.honeypot or "").strip():
        catalog.join_waitlist(session, str(body.email), body.wish)
    return {"ok": True}


@router.get("/orders/{session_id}")
def order(session_id: str, session: Session = Depends(get_session)) -> dict:
    found = catalog.order_status(session, session_id[:255])
    if found is None:
        raise HTTPException(status_code=404, detail="Order not found")
    return found


@router.post("/webhook")
async def stripe_webhook(request: Request, session: Session = Depends(get_session)) -> dict:
    payload = await request.body()
    try:
        event = stripe_api.verify_webhook(
            payload, request.headers.get("stripe-signature", ""), settings.stripe_webhook_secret.strip()
        )
    except stripe_api.StripeError as exc:
        logger.warning("Shop webhook refused: %s", exc)
        raise HTTPException(status_code=400, detail="Bad signature") from exc
    outcome = webhook.handle(session, event)
    logger.info("Shop webhook %s %s: %s", event.get("type"), event.get("id"), outcome)
    return {"received": True, "outcome": outcome}
