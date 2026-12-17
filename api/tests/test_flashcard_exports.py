"""Flashcard exports as background jobs: ask, print on the worker, list, download, expire."""
import asyncio
import io
from datetime import datetime, timedelta, timezone

import pytest
from factories import bearer, ensure_script, make_user
from lfd_jobs.queue import queue_step
from pypdf import PdfReader, PdfWriter
from sqlmodel import Session, select

from app.core.database import engine
from app.core.jobs import jobs
from app.models.lemma_script import LemmaScript
from app.models.models import Concept, FlashcardExport, FlashcardExportLog, Lemma
from app.services.flashcard_export_service import files, worker
from app.services.flashcard_export_service.worker import sweep_flashcard_exports
from app.services.flashcard_service import html_export
from app.services.flashcard_service.pdf_print import A7_PAGE_MM, fit_and_merge_pdfs
from app.worker import USER_HANDLERS, USER_LIMITS

MM = 72 / 25.4


def _cards(user_id: int, n: int) -> list[int]:
    """n concepts with a Dutch and an English lemma each; their ids in order."""
    ids = []
    with Session(engine) as session:
        nl = ensure_script(session, "nl", script_id=1)
        en = ensure_script(session, "en", script_id=1)
        for i in range(n):
            concept = Concept(user_id=user_id, term=f"word {i}")
            session.add(concept)
            session.flush()
            for code, script_id, text in (("nl", nl, f"woord {i}"), ("en", en, f"word {i}")):
                lemma = Lemma(concept_id=concept.id, language_code=code, status="active", source="test")
                session.add(lemma)
                session.flush()
                session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text=text))
            ids.append(concept.id)
        session.commit()
    return ids


def _blank_pdf(pages: int, size_pt=(227.04, 315.12)) -> bytes:
    w = PdfWriter()
    for _ in range(pages):
        w.add_blank_page(width=size_pt[0], height=size_pt[1])
    out = io.BytesIO()
    w.write(out)
    return out.getvalue()


@pytest.fixture
def fake_chromium(monkeypatch):
    """Print each HTML part as one blank page per card side (CI has no browser)."""
    seen: list[str] = []

    async def print_parts(htmls):
        out = []
        for html in htmls:
            seen.append(html)
            pages = html.count('class="card-page') or 2 * html.count('class="a4-sheet')
            out.append(_blank_pdf(max(pages, 1)))
        return out

    monkeypatch.setattr(html_export, "html_chunks_to_pdf_chromium", print_parts)
    return seen


def _ask(client, headers, ids, **extra):
    body = {"concept_ids": ids, "languages_front": ["nl"], "languages_back": ["en"], **extra}
    return client.post("/api/v1/flashcard-exports", headers=headers, json=body)


def _run_worker():
    return queue_step(jobs, USER_HANDLERS, limits=USER_LIMITS)()


def test_fit_and_merge_cuts_every_page_to_exact_a7_with_bleed_and_trim_boxes():
    merged = fit_and_merge_pdfs([_blank_pdf(2), _blank_pdf(1)], A7_PAGE_MM, 3)
    pages = PdfReader(io.BytesIO(merged)).pages
    assert len(pages) == 3
    for page in pages:
        assert float(page.mediabox.width) == pytest.approx(80 * MM, abs=0.01)
        assert float(page.mediabox.height) == pytest.approx(111 * MM, abs=0.01)
        # Cut from the top: the strip Chromium leaves at the bottom is outside the page.
        assert float(page.mediabox.top) == pytest.approx(315.12, abs=0.01)
        assert float(page.trimbox.width) == pytest.approx(74 * MM, abs=0.01)
        assert float(page.trimbox.height) == pytest.approx(105 * MM, abs=0.01)


def test_export_is_queued_printed_listed_and_downloadable(client, fake_chromium, monkeypatch):
    user = make_user(prefix="exp", is_admin=True)
    headers = bearer(user)
    ids = _cards(user.id, 7)
    pushes = []
    monkeypatch.setattr(
        "app.services.notification_service.push.send_flashcard_export_push",
        lambda session, export, ready: pushes.append((export.id, ready)),
    )

    r = _ask(client, headers, ids, include_title_card=True, landscape=False)
    assert r.status_code == 202, r.text
    export = r.json()
    assert export["status"] == "queued" and export["card_count"] == 7
    assert export["progress"]["cards_total"] == 7

    assert _run_worker() is True
    r = client.get(f"/api/v1/flashcard-exports/{export['id']}", headers=headers)
    done = r.json()
    assert done["status"] == "ready", done
    assert done["printed_count"] == 7 and done["page_count"] == 20  # title, guide, 7 cards, closing card; both sides
    assert done["file_size"] > 0 and done["expires_at"]
    assert done["filename"].startswith("talivo-flashcards-nl-en-a7-")
    assert pushes == [(export["id"], True)]

    listed = client.get("/api/v1/flashcard-exports", headers=headers).json()
    assert listed["max_cards"] == 1500 and [i["id"] for i in listed["items"]] == [export["id"]]

    link = client.get(f"/api/v1/flashcard-exports/{export['id']}/download", headers=headers).json()
    assert link["url"] is None  # no bucket in tests: the API serves the bytes
    pdf = client.get(f"/api/v1/flashcard-exports/{export['id']}/file", headers=headers)
    assert pdf.status_code == 200 and pdf.headers["content-type"] == "application/pdf"
    pages = PdfReader(io.BytesIO(pdf.content)).pages
    assert len(pages) == 20
    assert float(pages[0].mediabox.width) == pytest.approx(80 * MM, abs=0.01)

    other = bearer(make_user(prefix="other"))
    assert client.get(f"/api/v1/flashcard-exports/{export['id']}", headers=other).status_code == 404


def test_a_finished_export_is_in_the_inbox_until_the_export_is_deleted(client, fake_chromium):
    user = make_user(prefix="inbox", is_admin=True)
    headers = bearer(user)
    export_id = _ask(client, headers, _cards(user.id, 3)).json()["id"]
    assert _run_worker() is True

    listed = client.get("/api/v1/notifications", headers=headers).json()["notifications"]
    mine = [n for n in listed if n["type"] == "flashcard_export_ready"]
    assert len(mine) == 1 and not mine[0]["read"]
    assert mine[0]["flashcard_export_id"] == export_id and mine[0]["batch_count"] == 3

    assert client.delete(f"/api/v1/flashcard-exports/{export_id}", headers=headers).status_code == 204
    listed = client.get("/api/v1/notifications", headers=headers).json()["notifications"]
    assert not [n for n in listed if n["type"].startswith("flashcard_export")]


def test_a_large_a4_export_prints_in_parts_of_whole_sheets(client, fake_chromium):
    user = make_user(prefix="big", is_admin=True)
    ids = _cards(user.id, 200)
    r = _ask(client, bearer(user), ids, arrange_for_a4=True, include_title_card=True)
    assert r.status_code == 202
    assert _run_worker() is True
    # 200 cards + title, guide and closing card = 203 fronts: 26 sheets, printed 12 sheets (96 cards) at a time.
    assert len(fake_chromium) == 3
    assert [h.count('class="a4-sheet"') for h in fake_chromium] == [12, 12, 2]
    assert 'class="tc-mosaic-grid"' in fake_chromium[0]
    assert 'class="tc-mosaic-grid"' not in fake_chromium[1]
    assert 'class="tc ec ec--front"' in fake_chromium[0] and 'class="tc ec' not in fake_chromium[2]
    assert fake_chromium[0].count('tc-back--intro"') == 1 and fake_chromium[2].count('tc-back--intro"') == 1
    assert 'class="tc-back-logo"' in fake_chromium[2] and 'class="tc tc-back' not in fake_chromium[1]
    with Session(engine) as session:
        export = session.get(FlashcardExport, r.json()["id"])
        assert export.page_count == 2 * 26 and export.printed_count == 200


def test_more_than_1500_cards_is_refused(client):
    user = make_user(prefix="cap")
    r = _ask(client, bearer(user), list(range(1, 1502)))
    assert r.status_code == 422


def test_only_cards_the_user_may_see_are_exported(client):
    user = make_user(prefix="mine")
    stranger = make_user(prefix="theirs")
    mine = _cards(user.id, 2)
    theirs = _cards(stranger.id, 2)
    headers = bearer(user)

    assert _ask(client, headers, theirs).status_code == 404
    r = _ask(client, headers, [theirs[0], mine[1], theirs[1], mine[0]])
    assert r.status_code == 202, r.text
    assert r.json()["card_count"] == 2
    with Session(engine) as session:
        assert session.get(FlashcardExport, r.json()["id"]).concept_ids == [mine[1], mine[0]]
        # The refused ask took no free export.
        logs = session.exec(select(FlashcardExportLog).where(FlashcardExportLog.user_id == user.id)).all()
        assert len(logs) == 1


def test_free_users_get_one_export_a_week_and_a_failed_one_is_given_back(client, fake_chromium, monkeypatch):
    user = make_user(prefix="free")
    headers = bearer(user)
    ids = _cards(user.id, 2)
    monkeypatch.setattr(
        "app.services.notification_service.push.send_flashcard_export_push", lambda *a, **k: None
    )
    first = _ask(client, headers, ids)
    assert first.status_code == 202
    assert _ask(client, headers, ids).status_code == 403

    async def broken(htmls):
        raise RuntimeError("browser crashed")

    monkeypatch.setattr(html_export, "html_chunks_to_pdf_chromium", broken)
    assert _run_worker() is True  # attempt 1: retried
    with Session(engine) as session:
        job = jobs.get(session.get(FlashcardExport, first.json()["id"]).job_id)
        assert job.status == "pending"
    from sqlalchemy import update

    with engine.begin() as c:  # the retry is due now
        c.execute(update(jobs.table).where(jobs.table.c.id == job.id).values(run_after=datetime.now(timezone.utc)))
    assert _run_worker() is True  # attempt 2: failed for good
    failed = client.get(f"/api/v1/flashcard-exports/{first.json()['id']}", headers=headers).json()
    assert failed["status"] == "failed" and failed["error"]
    with Session(engine) as session:
        assert session.exec(select(FlashcardExportLog).where(FlashcardExportLog.user_id == user.id)).all() == []
    assert _ask(client, headers, ids).status_code == 202  # the week's export is back


def test_sweep_deletes_expired_files_and_again_makes_a_new_export(client, fake_chromium):
    user = make_user(prefix="old", is_admin=True)
    headers = bearer(user)
    ids = _cards(user.id, 1)
    export_id = _ask(client, headers, ids).json()["id"]
    _run_worker()
    with Session(engine) as session:
        export = session.get(FlashcardExport, export_id)
        key = export.file_key
        assert files.read_pdf(key) is not None
        export.expires_at = datetime.utcnow() - timedelta(minutes=1)
        session.add(export)
        session.commit()

    assert sweep_flashcard_exports() >= 1
    assert files.read_pdf(key) is None
    expired = client.get(f"/api/v1/flashcard-exports/{export_id}", headers=headers).json()
    assert expired["status"] == "expired"
    assert client.get(f"/api/v1/flashcard-exports/{export_id}/download", headers=headers).status_code == 410

    again = client.post(f"/api/v1/flashcard-exports/{export_id}/again", headers=headers)
    assert again.status_code == 202 and again.json()["id"] != export_id
    assert again.json()["card_count"] == 1


def test_sweep_deletes_files_no_export_points_to(client, fake_chromium, monkeypatch):
    user = make_user(prefix="orphan", is_admin=True)
    export_id = _ask(client, bearer(user), _cards(user.id, 1)).json()["id"]
    _run_worker()
    with Session(engine) as session:
        live = session.get(FlashcardExport, export_id).file_key
    stray = files.export_key(user.id, "00000000-0000-4000-8000-000000000000")
    files.put_pdf(stray, b"%PDF-1.4 left behind")

    sweep_flashcard_exports()
    assert files.read_pdf(stray) is not None  # may still be saving: kept for an hour

    monkeypatch.setattr(worker, "_ORPHAN_AFTER", timedelta(0))
    sweep_flashcard_exports()
    assert files.read_pdf(stray) is None
    assert files.read_pdf(live) is not None


def test_sweep_records_an_export_whose_job_died(client):
    user = make_user(prefix="lost", is_admin=True)
    headers = bearer(user)
    export_id = _ask(client, headers, _cards(user.id, 1)).json()["id"]
    with Session(engine) as session:
        export = session.get(FlashcardExport, export_id)
        jobs.cancel(export.job_id)
        export.created_at = datetime.utcnow() - timedelta(hours=1)
        session.add(export)
        session.commit()
    sweep_flashcard_exports()
    assert client.get(f"/api/v1/flashcard-exports/{export_id}", headers=headers).json()["status"] == "failed"


def test_deleting_a_queued_export_cancels_its_job(client):
    user = make_user(prefix="del", is_admin=True)
    headers = bearer(user)
    export = _ask(client, headers, _cards(user.id, 1)).json()
    with Session(engine) as session:
        job_id = session.get(FlashcardExport, export["id"]).job_id
    assert client.delete(f"/api/v1/flashcard-exports/{export['id']}", headers=headers).status_code == 204
    assert jobs.get(job_id).status == "cancelled"
    assert client.get("/api/v1/flashcard-exports", headers=headers).json()["items"] == []


def test_at_most_three_exports_wait_at_once(client):
    user = make_user(prefix="busy", is_admin=True)
    headers = bearer(user)
    ids = _cards(user.id, 1)
    for _ in range(3):
        assert _ask(client, headers, ids).status_code == 202
    assert _ask(client, headers, ids).status_code == 429


def test_deleting_the_account_deletes_its_exports_and_files(client, fake_chromium):
    user = make_user(prefix="gone", is_admin=True)
    headers = bearer(user)
    export_id = _ask(client, headers, _cards(user.id, 1)).json()["id"]
    _run_worker()
    with Session(engine) as session:
        key = session.get(FlashcardExport, export_id).file_key
    assert files.read_pdf(key) is not None
    assert client.delete("/api/v1/account", headers=headers).status_code in (200, 204)
    assert files.read_pdf(key) is None
    with Session(engine) as session:
        assert session.get(FlashcardExport, export_id) is None


def test_the_topic_sent_heads_the_title_card_and_export_again_keeps_it(client, fake_chromium):
    from app.models.concept_topic import ConceptTopic
    from app.models.topic import Topic

    user = make_user(prefix="topic", is_admin=True)
    headers = bearer(user)
    ids = _cards(user.id, 6)
    with Session(engine) as session:
        topic = Topic(name="A1.1 Vocab")
        session.add(topic)
        session.flush()
        topic_id = topic.id
        for cid in ids[:2]:  # a minority: only the topic sent puts it on the card
            session.add(ConceptTopic(concept_id=cid, topic_id=topic_id))
        session.commit()

    r = _ask(client, headers, ids, include_title_card=True, topic_id=topic_id)
    assert r.status_code == 202, r.text
    # The export says which topic it was made from, alone and in the list.
    assert r.json()["topic"] == "A1.1 Vocab"
    listed = client.get("/api/v1/flashcard-exports", headers=headers).json()["items"]
    assert [i["topic"] for i in listed] == ["A1.1 Vocab"]
    assert _run_worker() is True
    html = fake_chromium[0]
    assert 'class="tc-topic tc-topic--level">A1.1<' in html and ">Vocab<" in html

    again = client.post(f"/api/v1/flashcard-exports/{r.json()['id']}/again", headers=headers)
    with Session(engine) as session:
        assert session.get(FlashcardExport, again.json()["id"]).options["topic_id"] == topic_id


def test_a_landscape_export_prints_cards_on_their_side_and_export_again_keeps_it(client, fake_chromium):
    user = make_user(prefix="land", is_admin=True)
    headers = bearer(user)
    r = _ask(client, headers, _cards(user.id, 3), landscape=True)
    assert r.status_code == 202, r.text
    assert r.json()["landscape"] is True
    assert _run_worker() is True

    done = client.get(f"/api/v1/flashcard-exports/{r.json()['id']}", headers=headers).json()
    assert done["status"] == "ready" and done["landscape"] is True
    assert "-a7-landscape-" in done["filename"]
    assert "size: 111mm 80mm" in fake_chromium[0]
    pdf = client.get(f"/api/v1/flashcard-exports/{done['id']}/file", headers=headers)
    page = PdfReader(io.BytesIO(pdf.content)).pages[0]
    assert float(page.mediabox.width) == pytest.approx(111 * MM, abs=0.01)
    assert float(page.mediabox.height) == pytest.approx(80 * MM, abs=0.01)
    assert float(page.trimbox.width) == pytest.approx(105 * MM, abs=0.01)

    again = client.post(f"/api/v1/flashcard-exports/{done['id']}/again", headers=headers)
    assert again.json()["landscape"] is True


def test_older_app_builds_get_landscape_cards_too(client, fake_chromium):
    """Older app builds send no landscape field: they get the landscape arrangement."""
    user = make_user(prefix="old", is_admin=True)
    r = _ask(client, bearer(user), _cards(user.id, 1))
    assert r.json()["landscape"] is True
    assert _run_worker() is True
    assert "size: 111mm 80mm" in fake_chromium[0]


def test_exports_stay_portrait_when_the_switch_is_off(client, fake_chromium):
    user = make_user(prefix="port", is_admin=True)
    r = _ask(client, bearer(user), _cards(user.id, 1), landscape=False)
    assert r.json()["landscape"] is False
    assert _run_worker() is True
    assert "size: 80mm 111mm" in fake_chromium[0]


def test_words_on_the_cards_start_with_a_capital(client, fake_chromium):
    """As in the app: a word stored in lower case ("woord 0") prints as "Woord 0"."""
    user = make_user(prefix="caps", is_admin=True)
    _ask(client, bearer(user), _cards(user.id, 1))
    assert _run_worker() is True
    html = fake_chromium[0]
    assert "Woord 0" in html and "Word 0" in html
    assert ">woord 0<" not in html and ">word 0<" not in html


def _ask_old(client, headers, ids):
    """What app builds from before export jobs send: one request that answers with the PDF."""
    body = {"concept_ids": ids, "languages_front": ["nl"], "languages_back": ["en"]}
    return client.post("/api/v1/flashcard-export/pdf", headers=headers, json=body)


def test_the_old_pdf_request_is_printed_by_the_worker_not_the_api(client, fake_chromium, monkeypatch):
    """The API only waits: the worker prints the PDF, and the export lands in the history too."""
    from app.api.v1.endpoints import flashcard_export as old

    waits: list[int] = []

    async def worker_runs_meanwhile():
        waits.append(1)
        await asyncio.to_thread(_run_worker)  # the worker is its own process

    monkeypatch.setattr(old, "_pause", worker_runs_meanwhile)
    user = make_user(prefix="oldpdf", is_admin=True)
    headers = bearer(user)
    r = _ask_old(client, headers, _cards(user.id, 2))
    assert r.status_code == 200, r.text
    assert r.headers["content-type"] == "application/pdf"
    assert "talivo-flashcards-nl-en" in r.headers["content-disposition"]
    assert len(PdfReader(io.BytesIO(r.content)).pages) == 4
    assert waits == [1]
    listed = client.get("/api/v1/flashcard-exports", headers=headers).json()["items"]
    assert [e["status"] for e in listed] == ["ready"]


def test_the_old_pdf_request_gives_up_waiting_but_the_export_goes_on(client, monkeypatch):
    from app.api.v1.endpoints import flashcard_export as old

    monkeypatch.setattr(old, "WAIT_SECONDS", 0)
    user = make_user(prefix="oldslow", is_admin=True)
    headers = bearer(user)
    assert _ask_old(client, headers, _cards(user.id, 1)).status_code == 504
    listed = client.get("/api/v1/flashcard-exports", headers=headers).json()["items"]
    assert [e["status"] for e in listed] == ["queued"]


def test_the_old_pdf_request_answers_500_when_the_print_fails(client, monkeypatch):
    from app.api.v1.endpoints import flashcard_export as old

    async def broken(htmls):
        raise RuntimeError("no browser")

    async def worker_runs_meanwhile():
        await asyncio.to_thread(_run_worker)

    monkeypatch.setattr(html_export, "html_chunks_to_pdf_chromium", broken)
    monkeypatch.setattr(old, "_pause", worker_runs_meanwhile)
    monkeypatch.setattr(jobs, "retry_delay", timedelta(0))  # the second try at once, not 30 s later
    user = make_user(prefix="oldfail", is_admin=True)
    assert _ask_old(client, bearer(user), _cards(user.id, 1)).status_code == 500


def test_pack_words_print_in_pack_order_and_other_cards_after_them_as_asked(client):
    """Whatever order the app asks in: a pack's words by their number, the rest (sentences,
    user decks) after them in the order asked."""
    from app.models.concept_topic import ConceptTopic
    from app.models.enums import TopicVisibility, TopicWordType
    from app.models.topic import Topic

    user = make_user(prefix="packsort")
    third, loose_a, first, loose_b, second = _cards(user.id, 5)
    with Session(engine) as session:
        pack = Topic(name="A1.1 Vocab", visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
        session.add(pack)
        session.flush()
        for card, position in ((first, 1), (second, 2), (third, 3)):
            session.add(ConceptTopic(concept_id=card, topic_id=pack.id, position=position))
        session.commit()

    r = _ask(client, bearer(user), [third, loose_a, first, loose_b, second])
    assert r.status_code == 202, r.text
    with Session(engine) as session:
        stored = session.get(FlashcardExport, r.json()["id"]).concept_ids
    assert stored == [first, second, third, loose_a, loose_b]


def test_a_card_prints_only_the_exported_topic_at_its_top(client, fake_chromium):
    """A card in several topics names only the one the export was made from."""
    from app.models.concept_topic import ConceptTopic
    from app.models.topic import Topic

    user = make_user(prefix="onetopic", is_admin=True)
    headers = bearer(user)
    ids = _cards(user.id, 2)
    with Session(engine) as session:
        pack, other = Topic(name="A1.1 Vocab"), Topic(name="Food & Drink")
        session.add_all([pack, other])
        session.flush()
        pack_id = pack.id
        for cid in ids:
            session.add(ConceptTopic(concept_id=cid, topic_id=other.id))
        session.add(ConceptTopic(concept_id=ids[0], topic_id=pack_id))
        session.commit()

    assert _ask(client, headers, ids, topic_id=pack_id).status_code == 202
    assert _run_worker() is True
    html = fake_chromium[0]
    first, second = html.split('class="card-text"')[1], html.split('class="card-text"')[3]
    assert "A1.1 Vocab" in first and "Food & Drink" not in first
    # A card outside the exported topic keeps its own.
    assert "Food & Drink" in second


def test_cards_without_a_number_print_by_their_date_old_to_new(client):
    """Sentences: those with a date (the photo's) oldest first, the undated after, as asked."""
    user = make_user(prefix="datesort")
    new, undated_a, old, undated_b = _cards(user.id, 4)
    with Session(engine) as session:
        session.get(Concept, new).photo_created_at = datetime(2026, 5, 2)
        session.get(Concept, old).photo_created_at = datetime(2024, 3, 9)
        session.commit()

    r = _ask(client, bearer(user), [undated_b, new, undated_a, old])
    assert r.status_code == 202, r.text
    with Session(engine) as session:
        stored = session.get(FlashcardExport, r.json()["id"]).concept_ids
    assert stored == [old, new, undated_b, undated_a]


def test_the_native_language_is_the_front_of_each_card_and_first_on_the_title_card(client, fake_chromium):
    """Learning Dutch from English: English prints first (the front), Dutch on its back."""
    user = make_user(prefix="nativefront", is_admin=True)
    ids = _cards(user.id, 6)
    assert _ask(client, bearer(user), ids, include_title_card=True).status_code == 202
    assert _run_worker() is True
    html = fake_chromium[0]
    assert html.index(">Word 0<") < html.index(">Woord 0<") < html.index(">Word 1<")
    import re

    names = re.findall(r'class="tc-lang-name">([^<]+)<', html)
    assert len(names) == 2 and names[0].lower().startswith("en") and names[1].lower() in ("nl", "dutch")
