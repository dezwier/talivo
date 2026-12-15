"""The card shop: sets sold out until open with stock, checkouts hold stock, Stripe's webhook pays."""
import json
import time
from datetime import timedelta

import pytest
from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import engine
from app.models.shop import ShopOrder, ShopProduct, ShopWaitlist
from app.services.shop import catalog, emails, stripe_api

WEBHOOK_SECRET = "whsec_test"


@pytest.fixture
def stripe(monkeypatch):
    """Stripe as a fake: every checkout gets the next session id."""
    made: list[dict] = []

    def fake_create(secret_key, **kwargs):
        made.append(kwargs)
        sid = f"cs_test_{len(made)}"
        return {"id": sid, "url": f"https://checkout.stripe.com/c/pay/{sid}"}

    monkeypatch.setattr(settings, "stripe_secret_key", "sk_test_x")
    monkeypatch.setattr(settings, "stripe_webhook_secret", WEBHOOK_SECRET)
    monkeypatch.setattr(stripe_api, "create_checkout_session", fake_create)
    sent: list[tuple[str, str]] = []
    monkeypatch.setattr(emails, "send", lambda to, subject, text, reply_to=None: sent.append((to, subject)) or True)
    return {"made": made, "sent": sent}


def _set(stock=0, is_open=False, sku="a1.1-lt-en", level="A1.1"):
    with Session(engine) as session:
        session.add(
            ShopProduct(
                sku=sku, level=level, learning_language="lt", native_language="en",
                title=f"{level} · Lithuanian for English speakers", stock=stock, is_open=is_open,
            )
        )
        session.commit()


def _event(kind: str, sid: str, **fields) -> tuple[bytes, dict]:
    obj = {"id": sid, "object": "checkout.session", **fields}
    payload = json.dumps({"id": "evt_1", "type": kind, "data": {"object": obj}}).encode()
    header = stripe_api.sign_for_tests(payload, WEBHOOK_SECRET, int(time.time()))
    return payload, {"Stripe-Signature": header, "Content-Type": "application/json"}


PAID = {
    "payment_status": "paid",
    "amount_total": 2499,
    "payment_intent": "pi_1",
    "customer_details": {"email": "ann@example.com", "name": "Ann Peeters", "phone": "+32470000000"},
    "collected_information": {
        "shipping_details": {
            "name": "Ann Peeters",
            "address": {"line1": "Meir 1", "postal_code": "2000", "city": "Antwerpen", "country": "BE"},
        }
    },
}


def test_sold_out_without_stripe_or_stock(client, monkeypatch):
    monkeypatch.setattr(settings, "stripe_secret_key", "")
    _set(stock=10, is_open=True)
    body = client.get("/api/v1/shop").json()
    assert body["enabled"] is False
    assert body["sets"][0]["available"] == 0
    assert client.post("/api/v1/shop/checkout", json={"sku": "a1.1-lt-en"}).status_code == 409


def test_closed_or_empty_set_is_sold_out(client, stripe):
    _set(stock=0, is_open=True, sku="a")
    _set(stock=5, is_open=False, sku="b")
    sets = {s["sku"]: s for s in client.get("/api/v1/shop").json()["sets"]}
    assert sets["a"]["available"] == 0 and sets["b"]["available"] == 0
    res = client.post("/api/v1/shop/checkout", json={"sku": "b"})
    assert res.status_code == 409
    assert res.json()["detail"]["code"] == "sold_out"


def test_checkout_holds_stock_until_paid(client, stripe):
    _set(stock=2, is_open=True)
    res = client.post("/api/v1/shop/checkout", json={"sku": "a1.1-lt-en", "quantity": 2})
    assert res.status_code == 200
    assert res.json()["url"].startswith("https://checkout.stripe.com/")
    made = stripe["made"][0]
    [line] = made["line_items"]
    assert line.unit_amount_cents == 1999 and line.quantity == 2 and made["shipping_cents"] == 500
    assert made["ship_countries"] == ["BE", "NL", "LU"]
    assert "{CHECKOUT_SESSION_ID}" in made["success_url"]
    # Both sets are held: nobody else can buy one.
    assert client.get("/api/v1/shop").json()["sets"][0]["available"] == 0
    assert client.post("/api/v1/shop/checkout", json={"sku": "a1.1-lt-en"}).status_code == 409

    payload, headers = _event("checkout.session.completed", "cs_test_1", **PAID)
    res = client.post("/api/v1/shop/webhook", content=payload, headers=headers)
    assert res.json()["outcome"] == "paid"
    with Session(engine) as session:
        order = session.exec(select(ShopOrder)).one()
        assert order.status == "paid" and order.email == "ann@example.com"
        assert order.shipping_address["city"] == "Antwerpen"
        assert session.exec(select(ShopProduct)).one().stock == 0
    assert {s for _, s in stripe["sent"] if "on their way soon" in s}
    # Stripe sends it again: nothing changes twice.
    payload, headers = _event("checkout.session.completed", "cs_test_1", **PAID)
    assert client.post("/api/v1/shop/webhook", content=payload, headers=headers).json()["outcome"] == "already_paid"
    with Session(engine) as session:
        assert session.exec(select(ShopProduct)).one().stock == 0

    status = client.get("/api/v1/shop/orders/cs_test_1").json()
    assert status == {"status": "paid", "quantity": 2, "title": "A1.1 · Lithuanian for English speakers", "ships_within_days": 7}


def test_expired_checkout_gives_stock_back(client, stripe):
    _set(stock=1, is_open=True)
    client.post("/api/v1/shop/checkout", json={"sku": "a1.1-lt-en"})
    assert client.get("/api/v1/shop").json()["sets"][0]["available"] == 0
    payload, headers = _event("checkout.session.expired", "cs_test_1")
    assert client.post("/api/v1/shop/webhook", content=payload, headers=headers).json()["outcome"] == "expired"
    assert client.get("/api/v1/shop").json()["sets"][0]["available"] == 1


def test_hold_ends_by_itself(client, stripe):
    _set(stock=1, is_open=True)
    client.post("/api/v1/shop/checkout", json={"sku": "a1.1-lt-en"})
    with Session(engine) as session:
        later = catalog.utcnow() + timedelta(minutes=catalog.CHECKOUT_MINUTES + 1)
        product = session.exec(select(ShopProduct)).one()
        assert catalog.available(session, product, later) == 1


def test_webhook_needs_stripes_signature(client, stripe):
    payload, headers = _event("checkout.session.completed", "cs_test_1", **PAID)
    headers["Stripe-Signature"] = headers["Stripe-Signature"].replace("v1=", "v1=0")
    assert client.post("/api/v1/shop/webhook", content=payload, headers=headers).status_code == 400


def test_other_apps_checkouts_are_ignored(client, stripe):
    payload, headers = _event("checkout.session.completed", "cs_from_another_app", **PAID)
    assert client.post("/api/v1/shop/webhook", content=payload, headers=headers).json()["outcome"] == "ignored"


def test_bank_payment_holds_until_confirmed(client, stripe):
    _set(stock=1, is_open=True)
    client.post("/api/v1/shop/checkout", json={"sku": "a1.1-lt-en"})
    payload, headers = _event("checkout.session.completed", "cs_test_1", **{**PAID, "payment_status": "unpaid"})
    assert client.post("/api/v1/shop/webhook", content=payload, headers=headers).json()["outcome"] == "awaiting_payment"
    payload, headers = _event("checkout.session.async_payment_succeeded", "cs_test_1", **PAID)
    assert client.post("/api/v1/shop/webhook", content=payload, headers=headers).json()["outcome"] == "paid"


def test_waitlist(client):
    for _ in range(2):
        assert client.post("/api/v1/shop/waitlist", json={"email": "Ann@Example.com", "wish": "Lithuanian"}).status_code == 200
    client.post("/api/v1/shop/waitlist", json={"email": "bot@example.com", "honeypot": "x"})
    with Session(engine) as session:
        rows = session.exec(select(ShopWaitlist)).all()
        assert [(r.email, r.wish) for r in rows] == [("ann@example.com", "Lithuanian")]


def test_quantity_limits(client, stripe):
    _set(stock=50, is_open=True)
    assert client.post("/api/v1/shop/checkout", json={"sku": "a1.1-lt-en", "quantity": 0}).status_code == 422
    assert client.post("/api/v1/shop/checkout", json={"sku": "a1.1-lt-en", "quantity": 6}).status_code == 422


def test_one_checkout_holds_several_packs(admin_client, stripe, monkeypatch):
    monkeypatch.setattr(settings, "shop_notify_email", "shop@example.com")
    c = admin_client
    _set(stock=2, is_open=True, sku="a1.1-lt-en", level="A1.1")
    _set(stock=1, is_open=True, sku="a1.2-lt-en", level="A1.2")
    items = [{"sku": "a1.1-lt-en", "quantity": 1}, {"sku": "a1.2-lt-en", "quantity": 1}]
    assert c.post("/api/v1/shop/checkout", json={"items": items}).status_code == 200
    made = stripe["made"][0]
    assert [(line.name, line.quantity) for line in made["line_items"]] == [
        ("Talivo cards · A1.1 · Lithuanian for English speakers", 1),
        ("Talivo cards · A1.2 · Lithuanian for English speakers", 1),
    ]
    assert made["shipping_cents"] == 500  # one parcel
    sets = {s["sku"]: s["available"] for s in c.get("/api/v1/shop").json()["sets"]}
    assert sets == {"a1.1-lt-en": 1, "a1.2-lt-en": 0}

    payload, headers = _event("checkout.session.completed", "cs_test_1", **PAID)
    assert c.post("/api/v1/shop/webhook", content=payload, headers=headers).json()["outcome"] == "paid"
    with Session(engine) as session:
        assert {p.sku: p.stock for p in session.exec(select(ShopProduct)).all()} == {"a1.1-lt-en": 1, "a1.2-lt-en": 0}
    assert any(to == "shop@example.com" and "1 × A1.1" in s and "1 × A1.2" in s for to, s in stripe["sent"])
    order = c.get("/api/v1/admin/shop").json()["orders"][0]
    assert [(i["sku"], i["quantity"]) for i in order["items"]] == [("a1.1-lt-en", 1), ("a1.2-lt-en", 1)]
    assert order["quantity"] == 2
    c.post(f"/api/v1/admin/shop/orders/{order['id']}/cancel", json={"restock": True})
    with Session(engine) as session:
        assert {p.sku: p.stock for p in session.exec(select(ShopProduct)).all()} == {"a1.1-lt-en": 2, "a1.2-lt-en": 1}


def test_a_pack_sold_out_stops_the_whole_checkout(client, stripe):
    _set(stock=2, is_open=True, sku="a1.1-lt-en", level="A1.1")
    _set(stock=0, is_open=True, sku="a1.2-lt-en", level="A1.2")
    items = [{"sku": "a1.1-lt-en", "quantity": 1}, {"sku": "a1.2-lt-en", "quantity": 1}]
    res = client.post("/api/v1/shop/checkout", json={"items": items})
    assert res.status_code == 409 and "A1.2" in res.json()["detail"]["message"]
    assert client.get("/api/v1/shop").json()["sets"][0]["available"] == 2  # nothing held


def test_at_most_ten_sets_per_order(client, stripe):
    for n in (1, 2, 3):
        _set(stock=50, is_open=True, sku=f"a1.{n}-lt-en", level=f"A1.{n}")
    items = [{"sku": f"a1.{n}-lt-en", "quantity": 4} for n in (1, 2, 3)]
    assert client.post("/api/v1/shop/checkout", json={"items": items}).status_code == 422
    assert client.post("/api/v1/shop/checkout", json={"items": items[:2]}).status_code == 200


def test_packs_are_the_apps_public_vocab_packs(client):
    from app.models.concept import Concept
    from app.models.concept_topic import ConceptTopic
    from app.models.enums import TopicVisibility, TopicWordType
    from app.models.topic import Topic

    with Session(engine) as session:
        concept = Concept(term="cat")
        session.add(concept)
        session.flush()
        for name, visibility, cards in (
            ("A1.10 Vocab", TopicVisibility.PUBLIC, 1),
            ("A1.2 Vocab", TopicVisibility.PUBLIC, 1),
            ("A1.1 Vocab", TopicVisibility.PUBLIC, 1),
            ("A2.1 Vocab", TopicVisibility.PUBLIC, 0),  # no cards yet
            ("A1 Vocab", TopicVisibility.PUBLIC, 1),  # a band, not a pack
            ("A1.3 Vocab", TopicVisibility.PRIVATE, 1),  # someone's own deck
        ):
            topic = Topic(name=name, visibility=visibility, word_type=TopicWordType.WORDS)
            session.add(topic)
            session.flush()
            if cards:
                session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id, position=1))
        session.commit()
    packs = client.get("/api/v1/shop/packs").json()["packs"]
    assert packs == [{"level": "A1.1", "cards": 1}, {"level": "A1.2", "cards": 1}, {"level": "A1.10", "cards": 1}]


def test_admin_runs_the_shop(admin_client, stripe):
    c = admin_client
    res = c.post("/api/v1/admin/shop/sets", json={"level": "a1.1", "learning_language": "lt", "native_language": "en"})
    assert res.status_code == 200, res.text
    assert res.json()["sku"] == "a1.1-lt-en"
    assert res.json()["title"] == "A1.1 · LT for English (British) speakers"
    assert c.post("/api/v1/admin/shop/sets", json={"level": "A1.1", "learning_language": "lt", "native_language": "en"}).status_code == 409

    res = c.patch("/api/v1/admin/shop/sets/a1.1-lt-en", json={"stock": 3, "is_open": True})
    assert res.json()["available"] == 3

    c.post("/api/v1/shop/checkout", json={"sku": "a1.1-lt-en"})
    payload, headers = _event("checkout.session.completed", "cs_test_1", **PAID)
    c.post("/api/v1/shop/webhook", content=payload, headers=headers)

    overview = c.get("/api/v1/admin/shop").json()
    assert overview["counts"]["paid"] == 1
    order = overview["orders"][0]
    assert order["address"] == ["Meir 1", "2000 Antwerpen", "BE"]

    res = c.post(f"/api/v1/admin/shop/orders/{order['id']}/shipped", json={"tracking_url": "https://track.bpost.cloud/x"})
    assert res.json()["status"] == "shipped"
    assert any("are on their way (order" in s for _, s in stripe["sent"])

    res = c.post(f"/api/v1/admin/shop/orders/{order['id']}/cancel", json={"restock": True})
    assert res.json()["status"] == "cancelled"
    assert c.get("/api/v1/admin/shop").json()["products"][0]["stock"] == 3


def test_admin_needs_an_admin(client, auth_headers):
    assert client.get("/api/v1/admin/shop", headers=auth_headers).status_code == 403


def test_signature_check():
    body = b'{"type":"x"}'
    header = stripe_api.sign_for_tests(body, "s", 1000)
    assert stripe_api.verify_webhook(body, header, "s", now=1100)["type"] == "x"
    with pytest.raises(stripe_api.StripeError):
        stripe_api.verify_webhook(body, header, "s", now=2000)  # too old
    with pytest.raises(stripe_api.StripeError):
        stripe_api.verify_webhook(body, header, "other", now=1100)


def test_form_encoding():
    assert stripe_api._flatten({"a": [{"b": 1, "c": {"d": True}}], "e": None}) == [
        ("a[0][b]", "1"),
        ("a[0][c][d]", "true"),
    ]


def test_languages_for_the_picker(client):
    from app.models.language import Language

    with Session(engine) as session:
        session.add(Language(code="la", name="Latin", category="ancient"))
        session.add(Language(code="it", name="Italian"))
        session.commit()
    langs = client.get("/api/v1/shop/languages").json()["languages"]
    by_code = {lang["code"]: lang for lang in langs}
    assert by_code["la"]["category"] == "ancient"
    assert by_code["it"] == {"code": "it", "name": "Italian", "category": "living"}
    assert [lang["name"] for lang in langs] == sorted(lang["name"] for lang in langs)
