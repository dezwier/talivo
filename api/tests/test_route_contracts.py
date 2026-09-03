"""Regression checks for critical auth/topics route contracts."""

from fastapi.testclient import TestClient


EXPECTED_ROUTE_METHODS = {
    ("/api/v1/feedback", "post"),
    ("/api/v1/auth/firebase", "post"),
    ("/api/v1/auth/login", "post"),
    ("/api/v1/auth/register", "post"),
    ("/api/v1/auth/google", "post"),
    ("/api/v1/auth/apple", "post"),
    ("/api/v1/auth/linked-accounts", "get"),
    ("/api/v1/auth/link/google", "post"),
    ("/api/v1/auth/link/apple", "post"),
    ("/api/v1/auth/link/{provider}", "delete"),
    ("/api/v1/auth/update-languages", "patch"),
    ("/api/v1/auth/update-leitner-config", "patch"),
    ("/api/v1/auth/upload-profile-image", "post"),
    ("/api/v1/auth/update-daily-goal", "patch"),
    ("/api/v1/auth/check-username", "get"),
    ("/api/v1/auth/update-profile", "patch"),
    ("/api/v1/auth/push-preferences", "get"),
    ("/api/v1/auth/push-preferences", "patch"),
    ("/api/v1/auth/subscription", "post"),
    ("/api/v1/auth/device-token", "post"),
    ("/api/v1/auth/delete-user-data", "delete"),
    ("/api/v1/auth/all-data", "delete"),
    ("/api/v1/auth/account", "delete"),
    ("/api/v1/topics", "get"),
    ("/api/v1/topics/shared-with-me", "get"),
    ("/api/v1/topics/your-islands", "get"),
    ("/api/v1/topics/shared-by-me", "get"),
    ("/api/v1/topics/quota", "get"),
    ("/api/v1/topics", "post"),
    ("/api/v1/topics/{topic_id}", "get"),
    ("/api/v1/topics/{topic_id}", "put"),
    ("/api/v1/topics/{topic_id}/like", "post"),
    ("/api/v1/topics/{topic_id}/subscribe", "post"),
    ("/api/v1/topics/{topic_id}/share", "post"),
    ("/api/v1/topics/{topic_id}/shared-with", "get"),
    ("/api/v1/topics/{topic_id}/share/{user_id}", "delete"),
    ("/api/v1/topics/{topic_id}/share/{user_id}/cancel", "post"),
    ("/api/v1/topics/{topic_id}/share/accept", "post"),
    ("/api/v1/topics/{topic_id}/share/decline", "post"),
    ("/api/v1/topics/{topic_id}/leave-shared", "post"),
    ("/api/v1/topics/{topic_id}", "delete"),
    ("/api/v1/concepts", "get"),
    ("/api/v1/concepts/generate-only", "post"),
    ("/api/v1/concepts/by-term", "get"),
    ("/api/v1/concepts/{concept_id}", "get"),
    ("/api/v1/concepts/{concept_id}", "put"),
    ("/api/v1/concepts/{concept_id}", "delete"),
    ("/api/v1/dictionary", "post"),
    ("/api/v1/dictionary/facet-counts", "post"),
    ("/api/v1/lessons/generate", "post"),
    ("/api/v1/lessons/generate-exercises", "post"),
    ("/api/v1/lessons/complete", "post"),
    ("/api/v1/user-lemma-stats/summary", "post"),
    ("/api/v1/user-lemma-stats/exercises-daily", "post"),
    ("/api/v1/user-lemma-stats/leitner-distribution", "post"),
    ("/api/v1/user-lemma-stats/progress/{language_code}", "delete"),
    # Media / export / social surface (regression: routes must stay registered)
    ("/api/v1/concept-image/upload/{concept_id}", "post"),
    ("/api/v1/concept-image/generate-caption", "post"),
    ("/api/v1/concept-image/{concept_id}", "delete"),
    ("/api/v1/lemma-audio/generate", "post"),
    ("/api/v1/lemma-audio/generate-for-concept", "post"),
    ("/api/v1/lemma-audio/status/{job_id}", "get"),
    ("/api/v1/flashcard-export/quota", "get"),
    ("/api/v1/flashcard-export/pdf", "post"),
    ("/api/v1/admin/ops", "get"),
    ("/api/v1/admin/ops/cron-history", "get"),
    ("/api/v1/user-relationships/{target_user_id}", "get"),
    ("/api/v1/user-relationships/friend-request", "post"),
    ("/api/v1/user-relationships/friends/me", "get"),
    ("/api/v1/user-relationships/friends/me/list", "get"),
    ("/api/v1/conversations", "get"),
    ("/api/v1/conversations", "post"),
    ("/api/v1/conversations/{conversation_id}", "get"),
    ("/api/v1/conversations/{conversation_id}/messages", "post"),
    ("/api/v1/conversations/{conversation_id}/audio", "post"),
    ("/api/v1/conversations/{conversation_id}/audio-turn", "post"),
    ("/api/v1/conversations/{conversation_id}/reply", "post"),
    ("/api/v1/conversations/{conversation_id}/messages/{message_id}/audio", "get"),
    ("/api/v1/cefr-progress", "get"),
    ("/api/v1/cefr-progress/public/{user_id}", "get"),
}


def test_auth_and_topics_route_contracts_present(client: TestClient):
    """Critical auth/topics route+method contracts should exist in OpenAPI."""
    openapi = client.app.openapi()
    actual = set()
    for path, path_item in openapi.get("paths", {}).items():
        for method in path_item.keys():
            if method.lower() not in {
                "get",
                "post",
                "put",
                "patch",
                "delete",
                "options",
                "head",
                "trace",
            }:
                continue
            actual.add((path, method.lower()))

    missing = sorted(EXPECTED_ROUTE_METHODS - actual)
    assert not missing, f"Missing route contracts: {missing}"
