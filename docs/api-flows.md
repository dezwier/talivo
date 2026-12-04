# API Flow Documentation

This document focuses on request/response flow examples only.
For repository structure and boundaries, use `docs/architecture.md`.

## Flow 1: Authentication (password login)

```mermaid
sequenceDiagram
    participant User
    participant Flutter as Flutter App
    participant API as FastAPI Backend
    participant DB as Database

    User->>Flutter: Sign in (email, Google or Apple via Firebase)
    Flutter->>API: POST /api/v1/auth/firebase {id_token}
    API->>DB: Find or create user by Firebase uid
    DB-->>API: User data
    API-->>Flutter: JWT token + user data
    Flutter->>Flutter: Store token in AuthProvider
    Flutter->>User: Show authenticated UI
```

**Frontend**: `app/lib/src/features/profile/data/auth_profile_api.dart`, `auth_token_exchange.dart` (lfd_account for sign-in), and `app/lib/src/features/shared/providers/auth_provider.dart`  
**Backend**: `api/app/api/v1/endpoints/auth_login.py`, `auth_linking.py`, `auth_profile.py`, `auth_subscription.py`

## Flow 2: Dictionary read

```mermaid
sequenceDiagram
    participant User
    participant Flutter as Flutter App
    participant API as FastAPI Backend
    participant DB as Database

    User->>Flutter: Open Dictionary screen
    Flutter->>API: GET /api/v1/dictionary
    Note over Flutter,API: Includes filters: topics, languages, etc.
    API->>DB: Query concepts + lemmas
    DB-->>API: Concept data with lemmas
    API-->>Flutter: JSON array of concepts
    Flutter->>Flutter: Parse and display in DictionaryScreen
    Flutter->>User: Show dictionary items
```

**Frontend**: `app/lib/src/features/dictionary/presentation/screens/dictionary_screen.dart`  
**Backend**: `api/app/api/v1/endpoints/dictionary.py`

## Flow 3: Concept creation + lemma generation

```mermaid
sequenceDiagram
    participant User
    participant Flutter as Flutter App
    participant API as FastAPI Backend
    participant DB as Database

    User->>Flutter: Create new concept
    Flutter->>API: POST /api/v1/concepts
    Note over Flutter,API: {term, topic_id, description, ...}
    API->>DB: Insert concept
    DB-->>API: Created concept with ID
    API-->>Flutter: Concept data
    Flutter->>API: POST /api/v1/lemma-generation/generate
    Note over Flutter,API: {concept_id, language_codes}
    API->>API: Generate lemmas (AI/LLM)
    API->>DB: Insert lemmas
    DB-->>API: Created lemmas
    API-->>Flutter: Lemma data
    Flutter->>User: Show created concept with lemmas
```

**Frontend**: `app/lib/src/features/create/presentation/screens/create_screen.dart`  
**Backend**: `api/app/api/v1/endpoints/concepts.py`, `lemma_generation.py`

## Flow 4: Learning session

```mermaid
sequenceDiagram
    participant User
    participant Flutter as Flutter App
    participant API as FastAPI Backend
    participant DB as Database

    User->>Flutter: Start learning session
    Flutter->>API: GET /api/v1/user-lemma-stats/leitner-distribution
    API->>DB: Query user_lemma_script rows with filters
    DB-->>API: UserLemmaScript data
    API-->>Flutter: Leitner distribution stats
    Flutter->>Flutter: Select cards for session
    Flutter->>API: POST /api/v1/lessons
    Note over Flutter,API: Create lesson
    API->>DB: Insert lesson
    DB-->>API: Lesson ID
    API-->>Flutter: Lesson data
    loop For each exercise
        User->>Flutter: Answer exercise
        Flutter->>API: POST /api/v1/exercises
        Note over Flutter,API: {user_lemma_script_id, lesson_id, result, ...}
        API->>DB: Insert exercise + update UserLemmaScript
        Note over API,DB: Update leitner_bin, next_review_at
        DB-->>API: Success
        API-->>Flutter: Exercise data
    end
    Flutter->>API: PATCH /api/v1/lessons/{id}
    Note over Flutter,API: Update end_time
    API->>DB: Update lesson
    Flutter->>User: Show lesson summary
```

**Frontend**: `app/lib/src/features/learn/presentation/screens/learn_screen.dart`  
**Backend**: `api/app/api/v1/endpoints/lessons.py`, `user_lemma_script_stats.py`

## Flow 5: Concept image generation

```mermaid
sequenceDiagram
    participant User
    participant Flutter as Flutter App
    participant API as FastAPI Backend
    participant AI as AI Service
    participant DB as Database

    User->>Flutter: Request image for concept
    Flutter->>API: POST /api/v1/concept-image/generate
    Note over Flutter,API: {concept_id, term, description, ...}
    API->>AI: Generate image (DALL-E/Stable Diffusion)
    AI-->>API: Image URL
    API->>DB: Update concept.image_url
    DB-->>API: Success
    API-->>Flutter: Image URL
    Flutter->>Flutter: Display image with cache-busting
    Flutter->>User: Show generated image
```

**Frontend**: `app/lib/src/common_widgets/concept_drawer/concept_image_widget.dart`  
**Backend**: `api/app/api/v1/endpoints/concept_image.py`

## Flow 6: Lemma audio generation

```mermaid
sequenceDiagram
    participant User
    participant Flutter as Flutter App
    participant API as FastAPI Backend
    participant TTS as Text-to-Speech Service
    participant DB as Database

    User->>Flutter: Request audio for lemma
    Flutter->>API: POST /api/v1/lemma-audio/generate
    Note over Flutter,API: {lemma_id, language_code, term}
    API->>TTS: Generate audio
    TTS-->>API: Audio file URL
    API->>DB: Update lemma.audio_url
    DB-->>API: Success
    API-->>Flutter: Audio URL
    Flutter->>Flutter: Play audio
    Flutter->>User: Play pronunciation
```

**Frontend**: `app/lib/src/common_widgets/lemma_audio_player.dart`  
**Backend**: `api/app/api/v1/endpoints/lemma_audio.py`

## Endpoint references in these flows

- Auth: `/api/v1/auth/firebase`; account: `DELETE /api/v1/account/data`, `DELETE /api/v1/account`
- Dictionary: `/api/v1/dictionary`
- Concepts: `/api/v1/concepts`
- Lemma generation: `/api/v1/lemma/generate`
- Lessons: `/api/v1/lessons`
- User stats: `/api/v1/user-lemma-stats/*`
- Concept image: `/api/v1/concept-image/generate`
- Lemma audio: `/api/v1/lemma-audio/generate`

## Verification source

Endpoint prefixes are validated against route definitions in `api/app/api/v1/endpoints/*.py`.
For the full live contract, use FastAPI OpenAPI at `/docs` while the API is running.

