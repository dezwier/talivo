"""The admin's Shop page (private.learnfromdata.ai/admin/talivo/app/shop): sets, orders, waitlist."""
from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_admin_user
from app.models.models import User
from app.services.shop import admin
from app.services.shop.catalog import ShopError, utcnow

router = APIRouter(prefix="/admin/shop", tags=["admin"])


class NewSet(BaseModel):
    level: str = Field(max_length=16)
    learning_language: str = Field(max_length=16)
    native_language: str = Field(max_length=16)
    title: str | None = Field(default=None, max_length=120)


class SetChanges(BaseModel):
    title: str | None = Field(default=None, max_length=120)
    cards: int | None = Field(default=None, ge=1, le=2000)
    price_cents: int | None = Field(default=None, ge=50, le=100_000)
    shipping_cents: int | None = Field(default=None, ge=0, le=10_000)
    stock: int | None = Field(default=None, ge=-1000, le=100_000)
    is_open: bool | None = None
    ships_within_days: int | None = Field(default=None, ge=1, le=60)
    sort_order: int | None = None


class Shipped(BaseModel):
    tracking_url: str | None = Field(default=None, max_length=500)
    notify: bool = True


class Cancel(BaseModel):
    restock: bool = True


class Note(BaseModel):
    note: str = Field(default="", max_length=2000)


class Notified(BaseModel):
    ids: list[int]


def _fail(exc: ShopError) -> HTTPException:
    return HTTPException(status_code=exc.status, detail=exc.message)


@router.get("")
def overview(session: Session = Depends(get_session), _: User = Depends(get_current_admin_user)) -> dict:
    return admin.overview(session)


@router.post("/sets")
def create_set(body: NewSet, session: Session = Depends(get_session), _: User = Depends(get_current_admin_user)) -> dict:
    try:
        product = admin.create_product(session, body.level, body.learning_language, body.native_language, body.title)
    except ShopError as exc:
        raise _fail(exc) from exc
    return admin.product_row(session, product, utcnow())


@router.patch("/sets/{sku}")
def update_set(
    sku: str, body: SetChanges, session: Session = Depends(get_session), _: User = Depends(get_current_admin_user)
) -> dict:
    try:
        product = admin.update_product(session, sku, body.model_dump(exclude_none=True))
    except ShopError as exc:
        raise _fail(exc) from exc
    return admin.product_row(session, product, utcnow())


@router.post("/orders/{order_id}/shipped")
def shipped(
    order_id: int, body: Shipped, session: Session = Depends(get_session), _: User = Depends(get_current_admin_user)
) -> dict:
    try:
        order = admin.mark_shipped(session, order_id, body.tracking_url, body.notify)
    except ShopError as exc:
        raise _fail(exc) from exc
    return {"id": order.id, "status": order.status}


@router.post("/orders/{order_id}/cancel")
def cancel(
    order_id: int, body: Cancel, session: Session = Depends(get_session), _: User = Depends(get_current_admin_user)
) -> dict:
    try:
        order = admin.cancel(session, order_id, body.restock)
    except ShopError as exc:
        raise _fail(exc) from exc
    return {"id": order.id, "status": order.status}


@router.put("/orders/{order_id}/note")
def note(
    order_id: int, body: Note, session: Session = Depends(get_session), _: User = Depends(get_current_admin_user)
) -> dict:
    try:
        order = admin.set_note(session, order_id, body.note)
    except ShopError as exc:
        raise _fail(exc) from exc
    return {"id": order.id, "note": order.note}


@router.post("/waitlist/notified")
def waitlist_notified(
    body: Notified, session: Session = Depends(get_session), _: User = Depends(get_current_admin_user)
) -> dict:
    return {"updated": admin.mark_waitlist_notified(session, body.ids)}
