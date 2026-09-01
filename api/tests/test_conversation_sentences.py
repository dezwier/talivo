"""Sentence splitting for streamed Talks TTS."""
from app.services.conversation_service.sentences import take_complete_sentences


def test_take_complete_sentences_leaves_unfinished_clause():
    complete, leftover = take_complete_sentences("Hello there. How are")
    assert complete == ["Hello there."]
    assert leftover == "How are"


def test_take_complete_sentences_handles_question_and_exclaim():
    complete, leftover = take_complete_sentences("Really? Wow! Still going")
    assert complete == ["Really?", "Wow!"]
    assert leftover == "Still going"
