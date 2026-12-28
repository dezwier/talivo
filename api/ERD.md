# Entity Relationship Diagram

```mermaid
erDiagram
    User ||--o{ UserLemmaScript : "has progress rows"
    User ||--o{ Topic : "creates"
    User ||--o{ Concept : "creates"
    User ||--o{ Lesson : "has"
    
    Language ||--o{ Lemma : "has"
    Language ||--o{ Lesson : "uses"
    
    Topic ||--o{ Concept : "contains"
    
    Concept ||--o{ Lemma : "has"
    
    Lemma ||--o{ UserLemmaScript : "tracked in"
    
    Script ||--o{ UserLemmaScript : "linked script"
    
    UserLemmaScript ||--o{ Exercise : "practiced in"
    
    Lesson ||--o{ Exercise : "contains"
    
    User {
        int id PK
        string username UK
        string email UK
        string password
        string lang_native
        string lang_learning
        datetime created_at
    }
    
    Language {
        string code PK
        string name
    }
    
    Topic {
        int id PK
        string name
        string description
        string icon
        int user_id FK
        datetime created_at
    }
    
    Concept {
        int id PK
        int user_id FK
        string term
        string description
        string kind
        string kind_suggestion
        boolean needs_classification
        string attribution
        datetime photo_created_at
        datetime created_at
        datetime updated_at
    }
    
    Lemma {
        int id PK
        int concept_id FK
        string language_code FK
        string ipa
        string description
        float confidence_score
        string status
        string source
        string notes
        datetime created_at
        datetime updated_at
    }
    
    UserLemmaScript {
        int id PK
        int user_id FK
        int lemma_id FK
        int script_id FK
        datetime created_time
        datetime last_review_time
        int leitner_bin
        datetime next_review_at
        datetime graduated_at
    }
    
    Exercise {
        int id PK
        int user_lemma_script_id FK
        int lesson_id FK
        int user_theory_card_id FK
        int theory_question_id FK
        int user_symbol_card_id FK
        string exercise_type
        string result
        datetime start_time
        datetime end_time
    }
    
    Lesson {
        int id PK
        int user_id FK
        string learning_language FK
        string kind
        datetime start_time
        datetime end_time
        string client_id
    }

    TheoryCard {
        int id PK
        string native_language_code FK
        string learning_language_code FK
        int generation
        int step
        string name
        string repetition
        json content
        string card_llm_model
        datetime card_failed_at
        string image_path
        string image_model
        datetime image_failed_at
    }

    TheoryQuestion {
        int id PK
        int theory_card_id FK
        string slug
        datetime retired_at
    }

    UserTheoryCard {
        int id PK
        int user_id FK
        int theory_card_id FK
        int leitner_bin
        datetime next_review_at
    }

    UserSymbolCard {
        int id PK
        int user_id FK
        string language_code FK
        string symbol_key
        int leitner_bin
        datetime next_review_at
        datetime graduated_at
    }

    UserCourse {
        int id PK
        int user_id FK
        string native_language_code FK
        string learning_language_code FK
        int generation
    }

    CourseCatalogFailure {
        int id PK
        string native_language_code FK
        string learning_language_code FK
        datetime failed_at
    }

    TheoryCard ||--o{ TheoryQuestion : has
    TheoryCard ||--o{ UserTheoryCard : "in decks"
    User ||--o{ UserTheoryCard : has
    User ||--o{ UserCourse : pinned
    UserTheoryCard ||--o{ Exercise : practised
    TheoryQuestion ||--o{ Exercise : asked
    User ||--o{ UserSymbolCard : has
    UserSymbolCard ||--o{ Exercise : practised
```



