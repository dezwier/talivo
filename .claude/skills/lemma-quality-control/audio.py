"""Listen to the existing audio clips of a level's cards in one language.

    python audio.py survey   <work> <language> <band>   # -> <work>/audio.json: every card and its clip
    python audio.py download <work>                      # -> <work>/clips/<lemma id>.mp3
    python audio.py listen   <work> <model dir>          # -> <work>/heard.json (Whisper transcripts)
    python audio.py compare  <work>                      # -> <work>/scored.json, prints the doubtful clips

Needs TALIVO_HOST and API_CLIENT_SECRET (survey), network access to the media host in the clip
URLs (download; the API itself hands clips only to the app), ffmpeg, and
`pip install sherpa-onnx numpy rapidfuzz pykakasi`. The model is a multilingual Whisper from
https://github.com/k2-fsa/sherpa-onnx/releases/tag/asr-models (sherpa-onnx-whisper-medium.tar.bz2,
1.9 GB); `<model dir>` is the unpacked folder. About two seconds per clip on four cores.

A card's clip is the clip of the text it shows; a card without one gets it on first play, made
from that text, so only existing clips can be wrong. Clips stored as /assets/audio/<lemma>.mp3
are from before clips were kept per text: nothing records what they say.
"""
import collections
import concurrent.futures
import hashlib
import json
import os
import re
import subprocess
import sys
import unicodedata
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "language-pack-order"))
from cards import PACK_OWNER, _call  # noqa: E402

WHISPER = {"jp": "ja"}  # Talivo's code -> Whisper's, where they differ


def survey(work, language, band):
    topics = _call("/api/v1/topics")
    topics = topics if isinstance(topics, list) else topics.get("topics", topics.get("items", []))
    packs = sorted((int(m.group(1)), t["id"]) for t in topics if (m := re.match(rf"^{band}\.(\d+) Vocab$", t.get("name") or "")))
    rows, kinds = [], collections.Counter()
    for _, topic_id in packs:
        page = 1
        while True:
            items = _call("/api/v1/dictionary", {
                "filter_config": {"user_id": PACK_OWNER, "visible_languages": f"en,{language}", "topic_ids": str(topic_id),
                                  "include_without_topic": False, "learning_language": language},
                "page": page, "page_size": 100, "sort_by": "pack"})["items"]
            for item in items:
                lemma = next((x for x in item["lemmas"] if x["language_code"] == language), None)
                if lemma is None:
                    continue
                url = lemma.get("audio_path")
                kind = "none" if not url else "kept per text" if re.search(r"/assets/audio/\d+/[0-9a-f]{16}\.mp3", url) else "old format"
                kinds[kind] += 1
                rows.append({"language": language, "id": item["concept_id"], "lemma": lemma["id"], "word": lemma["translation"],
                             "texts": {s["script_code"]: s["text"] for s in lemma["script_texts"]}, "audio": url, "kind": kind})
            if len(items) < 100:
                break
            page += 1
    json.dump(rows, open(f"{work}/audio.json", "w"), ensure_ascii=False)
    print(f"{len(rows)} cards: {dict(kinds)}")


def download(work):
    os.makedirs(f"{work}/clips", exist_ok=True)
    rows = [r for r in json.load(open(f"{work}/audio.json")) if r["audio"]]

    def get(row):
        path = f"{work}/clips/{row['lemma']}.mp3"
        if not os.path.exists(path):
            request = urllib.request.Request(row["audio"], headers={"User-Agent": "curl/8"})
            open(path, "wb").write(urllib.request.urlopen(request, timeout=60).read())

    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        list(pool.map(get, rows))
    print(f"{len(rows)} clips in {work}/clips")


def listen(work, model):
    import numpy
    import sherpa_onnx

    rows = [r for r in json.load(open(f"{work}/audio.json")) if r["audio"]]
    name = next(f[:-len("encoder.int8.onnx")] for f in os.listdir(model) if f.endswith("encoder.int8.onnx"))
    language = WHISPER.get(rows[0]["language"], rows[0]["language"])
    recognizer = sherpa_onnx.OfflineRecognizer.from_whisper(
        encoder=f"{model}/{name}encoder.int8.onnx", decoder=f"{model}/{name}decoder.int8.onnx",
        tokens=f"{model}/{name}tokens.txt", language=language, task="transcribe", num_threads=4)
    silence = numpy.zeros(8000, numpy.float32)  # half a second around the word: short clips are heard better
    for row in rows:
        pcm = subprocess.run(["ffmpeg", "-v", "quiet", "-i", f"{work}/clips/{row['lemma']}.mp3", "-f", "s16le", "-ac", "1",
                              "-ar", "16000", "-"], capture_output=True).stdout
        sound = numpy.frombuffer(pcm, dtype=numpy.int16).astype(numpy.float32) / 32768
        stream = recognizer.create_stream()
        stream.accept_waveform(16000, numpy.concatenate([silence, sound, silence]))
        recognizer.decode_stream(stream)
        row["heard"], row["seconds"] = stream.result.text.strip(), round(len(pcm) / 32000, 2)
    json.dump(rows, open(f"{work}/heard.json", "w"), ensure_ascii=False, indent=0)
    print(f"{len(rows)} clips heard")


def _letters(text):
    text = unicodedata.normalize("NFD", text.lower())
    return re.sub(r"[^a-z0-9]", "", "".join(c for c in text if unicodedata.category(c) != "Mn"))


def _by_sound(text):
    """Latin letters reduced to roughly how they sound, so 'Aichu' is close to 'Ačiū'."""
    text = _letters(text)
    for a, b in (("ch", "c"), ("sh", "s"), ("zh", "z"), ("y", "i"), ("w", "v"), ("ie", "e"), ("uo", "o"), ("ou", "o"),
                 ("oo", "u"), ("ee", "i"), ("ck", "k"), ("c", "k"), ("q", "k"), ("x", "ks"), ("j", "i")):
        text = text.replace(a, b)
    return re.sub(r"(.)\1", r"\1", text)


def compare(work):
    from rapidfuzz import fuzz

    rows = json.load(open(f"{work}/heard.json"))
    if rows[0]["language"] == "jp":
        import pykakasi

        kakasi = pykakasi.kakasi()

        def sound(text):
            text = _letters("".join(part["hepburn"] for part in kakasi.convert(re.sub(r"[。、！？!?.,\s]", "", text))))
            for a, b in (("ou", "o"), ("oo", "o"), ("uu", "u"), ("ei", "e"), ("aa", "a"), ("ii", "i")):
                text = text.replace(a, b)
            return text
    else:
        sound = _by_sound
    for row in rows:
        wanted = {sound(text) for text in [row["word"], *row["texts"].values()]} - {""}
        row["score"] = max((fuzz.ratio(sound(row["heard"]), w) for w in wanted), default=0)
    json.dump(rows, open(f"{work}/scored.json", "w"), ensure_ascii=False, indent=0)
    print(f"{len(rows)} clips; say the word exactly: {sum(r['score'] == 100 for r in rows)}; "
          f"close (80-99): {sum(80 <= r['score'] < 100 for r in rows)}; doubtful (under 80): {sum(r['score'] < 80 for r in rows)}")
    for row in sorted(rows, key=lambda r: r["score"]):
        if row["score"] < 80:
            print(f"  {round(row['score'])} card {row['id']} {row['word']} | heard: {row['heard']} | {row['seconds']} s | {row['kind']}")


if __name__ == "__main__":
    command, *rest = sys.argv[1:]
    {"survey": survey, "download": download, "listen": listen, "compare": compare}[command](*rest)
