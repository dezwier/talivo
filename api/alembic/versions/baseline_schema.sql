CREATE TYPE public.lemma_gender AS ENUM (
    'masculine',
    'feminine',
    'neuter',
    'common',
    'uter',
    'animate',
    'inanimate',
    'personal',
    'impersonal',
    'virile',
    'nonvirile',
    'human',
    'nonhuman',
    'other'
);

CREATE TABLE public.admin_cron_run (
    id character varying(64) NOT NULL,
    job_type character varying(64) NOT NULL,
    status character varying(20) NOT NULL,
    started_at timestamp without time zone NOT NULL,
    finished_at timestamp without time zone,
    cancel_requested boolean NOT NULL,
    data json NOT NULL
);

CREATE TABLE public.admin_cron_run_log (
    id integer NOT NULL,
    run_id character varying(64) NOT NULL,
    line text NOT NULL
);

CREATE SEQUENCE public.admin_cron_run_log_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.admin_cron_run_log_id_seq OWNED BY public.admin_cron_run_log.id;

CREATE TABLE public.ai_conversation (
    id integer NOT NULL,
    user_id integer NOT NULL,
    language_code character varying(2) NOT NULL,
    cefr_level character varying(2) NOT NULL,
    title character varying(120),
    created_at timestamp without time zone NOT NULL,
    updated_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.ai_conversation_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.ai_conversation_id_seq OWNED BY public.ai_conversation.id;

CREATE TABLE public.ai_image_caption_usage_log (
    id integer NOT NULL,
    user_id integer NOT NULL,
    created_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.ai_image_caption_usage_log_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.ai_image_caption_usage_log_id_seq OWNED BY public.ai_image_caption_usage_log.id;

CREATE TABLE public.ai_message (
    id integer NOT NULL,
    conversation_id integer NOT NULL,
    role character varying(16) NOT NULL,
    text character varying NOT NULL,
    modality character varying(16) NOT NULL,
    seq integer NOT NULL,
    audio_mtime integer,
    word_count integer NOT NULL,
    correct_word_count integer,
    created_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.ai_message_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.ai_message_id_seq OWNED BY public.ai_message.id;

CREATE TABLE public.app_setting (
    key character varying(64) NOT NULL,
    value_json character varying NOT NULL,
    updated_at timestamp without time zone NOT NULL,
    updated_by_user_id integer
);

CREATE TABLE public.card_setup_state (
    concept_id integer NOT NULL,
    data json NOT NULL,
    updated_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.card_setup_state_concept_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.card_setup_state_concept_id_seq OWNED BY public.card_setup_state.concept_id;

CREATE TABLE public.concept (
    id integer NOT NULL,
    user_id integer,
    updated_by_user_id integer,
    term character varying NOT NULL,
    description character varying,
    cefr character varying(4),
    example_sentence character varying,
    word_type character varying(32),
    attribution character varying,
    photo_created_at timestamp without time zone,
    image_mtime integer,
    created_at timestamp without time zone NOT NULL,
    updated_at timestamp without time zone
);

CREATE TABLE public.concept_creation_log (
    id integer NOT NULL,
    user_id integer NOT NULL,
    created_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.concept_creation_log_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.concept_creation_log_id_seq OWNED BY public.concept_creation_log.id;

CREATE SEQUENCE public.concept_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.concept_id_seq OWNED BY public.concept.id;

CREATE TABLE public.concept_topic (
    concept_id integer NOT NULL,
    topic_id integer NOT NULL
);

CREATE TABLE public.content_report (
    id integer NOT NULL,
    target_type character varying(16) NOT NULL,
    target_id integer NOT NULL,
    lemma_source_id integer,
    lemma_target_id integer,
    reported_by_user_id integer NOT NULL,
    owned_by_user_id integer,
    reason_text character varying,
    reason_code character varying(64) NOT NULL,
    status character varying(32) NOT NULL,
    priority integer,
    created_at timestamp without time zone NOT NULL,
    image_url character varying
);

CREATE SEQUENCE public.content_report_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.content_report_id_seq OWNED BY public.content_report.id;

CREATE TABLE public.exercise (
    id integer NOT NULL,
    user_lemma_script_id integer,
    lesson_id integer NOT NULL,
    exercise_type character varying NOT NULL,
    result character varying NOT NULL,
    start_time timestamp without time zone NOT NULL,
    end_time timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.exercise_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.exercise_id_seq OWNED BY public.exercise.id;

CREATE TABLE public.flashcard_export_log (
    id integer NOT NULL,
    user_id integer NOT NULL,
    created_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.flashcard_export_log_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.flashcard_export_log_id_seq OWNED BY public.flashcard_export_log.id;

CREATE TABLE public.grammar_breakdown (
    id integer NOT NULL,
    lemma_id integer NOT NULL,
    explanation_language_code character varying(2) NOT NULL,
    explanation character varying NOT NULL
);

CREATE SEQUENCE public.grammar_breakdown_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.grammar_breakdown_id_seq OWNED BY public.grammar_breakdown.id;

CREATE TABLE public.grammar_catalog (
    id integer NOT NULL,
    native_language_code character varying(2) NOT NULL,
    learning_language_code character varying(2) NOT NULL,
    name character varying NOT NULL,
    model character varying(128) NOT NULL,
    time_inserted timestamp without time zone NOT NULL,
    step integer,
    description character varying NOT NULL,
    example character varying NOT NULL,
    cefr character varying(4) NOT NULL,
    title character varying,
    article_description character varying,
    text character varying,
    article_model character varying(128),
    article_time_inserted timestamp without time zone,
    quiz_weight character varying(16)
);

CREATE SEQUENCE public.grammar_catalog_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.grammar_catalog_id_seq OWNED BY public.grammar_catalog.id;

CREATE TABLE public.grammar_question (
    id integer NOT NULL,
    grammar_catalog_id integer NOT NULL,
    slug character varying(128) NOT NULL,
    model character varying(128) NOT NULL,
    time_inserted timestamp without time zone NOT NULL,
    sort_order integer NOT NULL,
    chapter integer NOT NULL,
    type character varying(16) NOT NULL,
    kind character varying(16),
    prompt character varying NOT NULL,
    explain character varying NOT NULL,
    payload json NOT NULL
);

CREATE SEQUENCE public.grammar_question_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.grammar_question_id_seq OWNED BY public.grammar_question.id;

CREATE TABLE public.grammar_tag (
    grammar_catalog_id integer NOT NULL,
    lemma_id integer NOT NULL,
    confidence_score double precision NOT NULL,
    is_primary boolean NOT NULL,
    native_language_code character varying(2) NOT NULL,
    learning_language_code character varying(2) NOT NULL,
    created_at timestamp without time zone NOT NULL
);

CREATE TABLE public.language_script (
    language_code character varying(2) NOT NULL,
    script_id integer NOT NULL,
    is_default boolean NOT NULL,
    is_pronunciation boolean NOT NULL,
    learning_order integer NOT NULL
);

CREATE TABLE public.languages (
    code character varying(2) NOT NULL,
    name character varying NOT NULL,
    has_gender boolean NOT NULL,
    has_multiple_articles boolean NOT NULL,
    category character varying(16) NOT NULL
);

CREATE TABLE public.lemma (
    id integer NOT NULL,
    concept_id integer NOT NULL,
    updated_by_user_id integer,
    language_code character varying(2) NOT NULL,
    entry_kind character varying DEFAULT 'sentence'::character varying NOT NULL,
    ipa character varying,
    description character varying,
    confidence_score double precision,
    status character varying,
    source character varying,
    notes character varying,
    audio_mtime integer,
    created_at timestamp without time zone NOT NULL,
    updated_at timestamp without time zone
);

CREATE SEQUENCE public.lemma_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.lemma_id_seq OWNED BY public.lemma.id;

CREATE TABLE public.lemma_script (
    lemma_id integer NOT NULL,
    script_id integer NOT NULL,
    text character varying NOT NULL
);

CREATE TABLE public.lemma_word (
    lemma_id integer NOT NULL,
    pos character varying,
    gender public.lemma_gender,
    article character varying,
    example_sentence character varying
);

CREATE TABLE public.lesson (
    id integer NOT NULL,
    user_id integer NOT NULL,
    learning_language character varying(2) NOT NULL,
    kind character varying NOT NULL,
    start_time timestamp without time zone NOT NULL,
    end_time timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.lesson_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.lesson_id_seq OWNED BY public.lesson.id;

CREATE TABLE public.lfd_jobs (
    id character varying(64) NOT NULL,
    queue character varying(50) DEFAULT 'default'::character varying NOT NULL,
    kind character varying(100) NOT NULL,
    subject character varying(200),
    owner character varying(100),
    payload json NOT NULL,
    progress json,
    result json,
    status character varying(20) NOT NULL,
    error_code character varying(64),
    error text,
    priority integer DEFAULT 0 NOT NULL,
    dedupe_key character varying(200),
    attempts integer DEFAULT 0 NOT NULL,
    max_attempts integer DEFAULT 1 NOT NULL,
    cancel_requested boolean DEFAULT false NOT NULL,
    run_after timestamp with time zone NOT NULL,
    created_at timestamp with time zone NOT NULL,
    updated_at timestamp with time zone NOT NULL,
    started_at timestamp with time zone,
    finished_at timestamp with time zone,
    locked_until timestamp with time zone,
    lease_token character varying(36),
    worker character varying(200)
);

CREATE TABLE public.lfd_llm_usage (
    id bigint NOT NULL,
    created_at timestamp with time zone NOT NULL,
    feature character varying(64) NOT NULL,
    model character varying(64) NOT NULL,
    user_id character varying(64),
    input_tokens integer NOT NULL,
    cached_tokens integer NOT NULL,
    output_tokens integer NOT NULL,
    images integer NOT NULL,
    audio_seconds double precision NOT NULL,
    cost_usd double precision NOT NULL
);

CREATE SEQUENCE public.lfd_llm_usage_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.lfd_llm_usage_id_seq OWNED BY public.lfd_llm_usage.id;

CREATE TABLE public.scheduled_cron_run (
    id character varying(36) NOT NULL,
    job_id character varying(64) NOT NULL,
    started_at timestamp without time zone NOT NULL,
    finished_at timestamp without time zone,
    exit_code integer,
    duration_s double precision,
    summary text
);

CREATE TABLE public.script (
    id integer NOT NULL,
    code character varying NOT NULL,
    name character varying NOT NULL,
    type character varying NOT NULL,
    learning_font_size double precision DEFAULT '1.2'::double precision NOT NULL,
    show_in_app boolean NOT NULL
);

CREATE SEQUENCE public.script_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.script_id_seq OWNED BY public.script.id;

CREATE TABLE public.subscription (
    id integer NOT NULL,
    user_id integer NOT NULL,
    store character varying(32) NOT NULL,
    store_subscription_id character varying(512) NOT NULL,
    product_id character varying(64) NOT NULL,
    status character varying(32) NOT NULL,
    expires_at_utc timestamp without time zone NOT NULL,
    started_at_utc timestamp without time zone,
    created_at timestamp without time zone NOT NULL,
    updated_at timestamp without time zone NOT NULL,
    revoked_at_utc timestamp without time zone
);

CREATE SEQUENCE public.subscription_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.subscription_id_seq OWNED BY public.subscription.id;

CREATE TABLE public.topic (
    id integer NOT NULL,
    name character varying NOT NULL,
    description character varying,
    icon character varying,
    visibility character varying,
    word_type character varying,
    created_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.topic_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.topic_id_seq OWNED BY public.topic.id;

CREATE TABLE public.trophy (
    id integer NOT NULL,
    user_id integer NOT NULL,
    category character varying NOT NULL,
    period_type character varying NOT NULL,
    period_start timestamp without time zone NOT NULL,
    rank integer NOT NULL,
    language_code character varying
);

CREATE SEQUENCE public.trophy_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.trophy_id_seq OWNED BY public.trophy.id;

CREATE TABLE public."user" (
    id integer NOT NULL,
    username character varying NOT NULL,
    email character varying NOT NULL,
    firebase_uid character varying,
    lang_native character varying NOT NULL,
    lang_learning character varying NOT NULL,
    created_at timestamp without time zone NOT NULL,
    full_name character varying,
    image_url character varying,
    leitner_interval_start integer NOT NULL,
    daily_goal integer NOT NULL,
    is_admin boolean NOT NULL,
    timezone character varying(64),
    trophy_write_count integer NOT NULL,
    trophy_learn_count integer NOT NULL,
    trophy_graduate_count integer NOT NULL,
    push_card_creation_enabled boolean NOT NULL,
    push_cards_due_enabled boolean NOT NULL,
    push_daily_reminder_enabled boolean NOT NULL,
    push_trophy_enabled boolean NOT NULL,
    push_sharing_enabled boolean NOT NULL,
    push_friend_requests_enabled boolean NOT NULL,
    daily_reminder_minutes integer NOT NULL,
    last_daily_reminder_sent_at timestamp without time zone,
    last_due_notification_sent_at timestamp without time zone,
    last_known_due_cards_count integer
);

CREATE TABLE public.user_device_token (
    id integer NOT NULL,
    user_id integer NOT NULL,
    token character varying NOT NULL,
    platform character varying NOT NULL,
    created_at timestamp without time zone NOT NULL,
    last_used_at timestamp without time zone
);

CREATE SEQUENCE public.user_device_token_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_device_token_id_seq OWNED BY public.user_device_token.id;

CREATE TABLE public.user_grammar (
    id integer NOT NULL,
    user_id integer NOT NULL,
    grammar_catalog_id integer NOT NULL,
    is_favorite boolean NOT NULL,
    is_read boolean NOT NULL,
    total_read_seconds integer NOT NULL,
    session_started_at timestamp without time zone,
    created_at timestamp without time zone NOT NULL,
    updated_at timestamp without time zone NOT NULL
);

CREATE TABLE public.user_grammar_catalog (
    id integer NOT NULL,
    user_id integer NOT NULL,
    native_language_code character varying(2) NOT NULL,
    learning_language_code character varying(2) NOT NULL,
    model character varying(128) NOT NULL,
    time_inserted timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.user_grammar_catalog_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_grammar_catalog_id_seq OWNED BY public.user_grammar_catalog.id;

CREATE SEQUENCE public.user_grammar_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_grammar_id_seq OWNED BY public.user_grammar.id;

CREATE TABLE public.user_grammar_question (
    id integer NOT NULL,
    user_id integer NOT NULL,
    grammar_question_id integer NOT NULL,
    succeeded boolean NOT NULL,
    liked boolean NOT NULL,
    disliked boolean NOT NULL,
    answered_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.user_grammar_question_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_grammar_question_id_seq OWNED BY public.user_grammar_question.id;

CREATE TABLE public.user_grammar_read_event (
    id integer NOT NULL,
    user_id integer NOT NULL,
    grammar_catalog_id integer NOT NULL,
    learning_language character varying(2) NOT NULL,
    started_at timestamp without time zone NOT NULL,
    ended_at timestamp without time zone NOT NULL,
    duration_seconds integer NOT NULL,
    created_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.user_grammar_read_event_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_grammar_read_event_id_seq OWNED BY public.user_grammar_read_event.id;

CREATE SEQUENCE public.user_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_id_seq OWNED BY public."user".id;

CREATE TABLE public.user_language_progress (
    id integer NOT NULL,
    user_id integer NOT NULL,
    language_code character varying(2) NOT NULL,
    cefr_level character varying(4),
    updated_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.user_language_progress_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_language_progress_id_seq OWNED BY public.user_language_progress.id;

CREATE TABLE public.user_lemma_script (
    id integer NOT NULL,
    user_id integer NOT NULL,
    lemma_id integer NOT NULL,
    script_id integer NOT NULL,
    created_time timestamp without time zone NOT NULL,
    last_review_time timestamp without time zone,
    leitner_bin integer NOT NULL,
    next_review_at timestamp without time zone,
    graduated_at timestamp without time zone
);

CREATE SEQUENCE public.user_lemma_script_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_lemma_script_id_seq OWNED BY public.user_lemma_script.id;

CREATE TABLE public.user_notification (
    id integer NOT NULL,
    user_id integer NOT NULL,
    type character varying NOT NULL,
    topic_id integer,
    actor_user_id integer,
    concept_id integer,
    batch_count integer,
    trophy_id integer,
    read boolean NOT NULL,
    created_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.user_notification_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_notification_id_seq OWNED BY public.user_notification.id;

CREATE TABLE public.user_skill_xp (
    id integer NOT NULL,
    user_id integer NOT NULL,
    language_code character varying(2) NOT NULL,
    skill character varying(32) NOT NULL,
    xp integer NOT NULL,
    updated_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.user_skill_xp_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_skill_xp_id_seq OWNED BY public.user_skill_xp.id;

CREATE TABLE public.user_topic (
    user_id integer NOT NULL,
    topic_id integer NOT NULL,
    owner boolean NOT NULL,
    liked boolean NOT NULL,
    subscribed boolean NOT NULL,
    shared boolean NOT NULL,
    share_status character varying DEFAULT 'none'::character varying NOT NULL,
    share_requested_by_user_id integer,
    share_requested_at timestamp without time zone,
    share_responded_at timestamp without time zone
);

CREATE TABLE public.user_user (
    id integer NOT NULL,
    user_id1 integer NOT NULL,
    user_id2 integer NOT NULL,
    relationship_type character varying(32) NOT NULL,
    action_user_id integer NOT NULL,
    created_at timestamp without time zone NOT NULL,
    updated_at timestamp without time zone NOT NULL
);

CREATE SEQUENCE public.user_user_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.user_user_id_seq OWNED BY public.user_user.id;

ALTER TABLE ONLY public.admin_cron_run_log ALTER COLUMN id SET DEFAULT nextval('public.admin_cron_run_log_id_seq'::regclass);

ALTER TABLE ONLY public.ai_conversation ALTER COLUMN id SET DEFAULT nextval('public.ai_conversation_id_seq'::regclass);

ALTER TABLE ONLY public.ai_image_caption_usage_log ALTER COLUMN id SET DEFAULT nextval('public.ai_image_caption_usage_log_id_seq'::regclass);

ALTER TABLE ONLY public.ai_message ALTER COLUMN id SET DEFAULT nextval('public.ai_message_id_seq'::regclass);

ALTER TABLE ONLY public.card_setup_state ALTER COLUMN concept_id SET DEFAULT nextval('public.card_setup_state_concept_id_seq'::regclass);

ALTER TABLE ONLY public.concept ALTER COLUMN id SET DEFAULT nextval('public.concept_id_seq'::regclass);

ALTER TABLE ONLY public.concept_creation_log ALTER COLUMN id SET DEFAULT nextval('public.concept_creation_log_id_seq'::regclass);

ALTER TABLE ONLY public.content_report ALTER COLUMN id SET DEFAULT nextval('public.content_report_id_seq'::regclass);

ALTER TABLE ONLY public.exercise ALTER COLUMN id SET DEFAULT nextval('public.exercise_id_seq'::regclass);

ALTER TABLE ONLY public.flashcard_export_log ALTER COLUMN id SET DEFAULT nextval('public.flashcard_export_log_id_seq'::regclass);

ALTER TABLE ONLY public.grammar_breakdown ALTER COLUMN id SET DEFAULT nextval('public.grammar_breakdown_id_seq'::regclass);

ALTER TABLE ONLY public.grammar_catalog ALTER COLUMN id SET DEFAULT nextval('public.grammar_catalog_id_seq'::regclass);

ALTER TABLE ONLY public.grammar_question ALTER COLUMN id SET DEFAULT nextval('public.grammar_question_id_seq'::regclass);

ALTER TABLE ONLY public.lemma ALTER COLUMN id SET DEFAULT nextval('public.lemma_id_seq'::regclass);

ALTER TABLE ONLY public.lesson ALTER COLUMN id SET DEFAULT nextval('public.lesson_id_seq'::regclass);

ALTER TABLE ONLY public.lfd_llm_usage ALTER COLUMN id SET DEFAULT nextval('public.lfd_llm_usage_id_seq'::regclass);

ALTER TABLE ONLY public.script ALTER COLUMN id SET DEFAULT nextval('public.script_id_seq'::regclass);

ALTER TABLE ONLY public.subscription ALTER COLUMN id SET DEFAULT nextval('public.subscription_id_seq'::regclass);

ALTER TABLE ONLY public.topic ALTER COLUMN id SET DEFAULT nextval('public.topic_id_seq'::regclass);

ALTER TABLE ONLY public.trophy ALTER COLUMN id SET DEFAULT nextval('public.trophy_id_seq'::regclass);

ALTER TABLE ONLY public."user" ALTER COLUMN id SET DEFAULT nextval('public.user_id_seq'::regclass);

ALTER TABLE ONLY public.user_device_token ALTER COLUMN id SET DEFAULT nextval('public.user_device_token_id_seq'::regclass);

ALTER TABLE ONLY public.user_grammar ALTER COLUMN id SET DEFAULT nextval('public.user_grammar_id_seq'::regclass);

ALTER TABLE ONLY public.user_grammar_catalog ALTER COLUMN id SET DEFAULT nextval('public.user_grammar_catalog_id_seq'::regclass);

ALTER TABLE ONLY public.user_grammar_question ALTER COLUMN id SET DEFAULT nextval('public.user_grammar_question_id_seq'::regclass);

ALTER TABLE ONLY public.user_grammar_read_event ALTER COLUMN id SET DEFAULT nextval('public.user_grammar_read_event_id_seq'::regclass);

ALTER TABLE ONLY public.user_language_progress ALTER COLUMN id SET DEFAULT nextval('public.user_language_progress_id_seq'::regclass);

ALTER TABLE ONLY public.user_lemma_script ALTER COLUMN id SET DEFAULT nextval('public.user_lemma_script_id_seq'::regclass);

ALTER TABLE ONLY public.user_notification ALTER COLUMN id SET DEFAULT nextval('public.user_notification_id_seq'::regclass);

ALTER TABLE ONLY public.user_skill_xp ALTER COLUMN id SET DEFAULT nextval('public.user_skill_xp_id_seq'::regclass);

ALTER TABLE ONLY public.user_user ALTER COLUMN id SET DEFAULT nextval('public.user_user_id_seq'::regclass);

ALTER TABLE ONLY public.admin_cron_run_log
    ADD CONSTRAINT admin_cron_run_log_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.admin_cron_run
    ADD CONSTRAINT admin_cron_run_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.ai_conversation
    ADD CONSTRAINT ai_conversation_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.ai_image_caption_usage_log
    ADD CONSTRAINT ai_image_caption_usage_log_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.ai_message
    ADD CONSTRAINT ai_message_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.app_setting
    ADD CONSTRAINT app_setting_pkey PRIMARY KEY (key);

ALTER TABLE ONLY public.card_setup_state
    ADD CONSTRAINT card_setup_state_pkey PRIMARY KEY (concept_id);

ALTER TABLE ONLY public.lemma
    ADD CONSTRAINT cards_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.concept_creation_log
    ADD CONSTRAINT concept_creation_log_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.concept_topic
    ADD CONSTRAINT concept_topic_pkey PRIMARY KEY (concept_id, topic_id);

ALTER TABLE ONLY public.concept
    ADD CONSTRAINT concepts_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.content_report
    ADD CONSTRAINT content_report_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.flashcard_export_log
    ADD CONSTRAINT flashcard_export_log_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.grammar_breakdown
    ADD CONSTRAINT grammar_breakdown_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.grammar_catalog
    ADD CONSTRAINT grammar_catalog_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.grammar_question
    ADD CONSTRAINT grammar_question_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.grammar_tag
    ADD CONSTRAINT grammar_tag_pkey PRIMARY KEY (grammar_catalog_id, lemma_id);

ALTER TABLE ONLY public.language_script
    ADD CONSTRAINT language_script_pkey PRIMARY KEY (language_code, script_id);

ALTER TABLE ONLY public.languages
    ADD CONSTRAINT languages_pkey PRIMARY KEY (code);

ALTER TABLE ONLY public.lemma_script
    ADD CONSTRAINT lemma_script_pkey PRIMARY KEY (lemma_id, script_id);

ALTER TABLE ONLY public.lemma_word
    ADD CONSTRAINT lemma_word_pkey PRIMARY KEY (lemma_id);

ALTER TABLE ONLY public.lesson
    ADD CONSTRAINT lesson_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.lfd_jobs
    ADD CONSTRAINT lfd_jobs_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.lfd_llm_usage
    ADD CONSTRAINT lfd_llm_usage_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.scheduled_cron_run
    ADD CONSTRAINT scheduled_cron_run_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.script
    ADD CONSTRAINT script_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.subscription
    ADD CONSTRAINT subscription_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.topic
    ADD CONSTRAINT topics_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.trophy
    ADD CONSTRAINT trophy_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.ai_message
    ADD CONSTRAINT uq_ai_message_conversation_seq UNIQUE (conversation_id, seq);

ALTER TABLE ONLY public.grammar_breakdown
    ADD CONSTRAINT uq_grammar_breakdown_lemma_explanation_lang UNIQUE (lemma_id, explanation_language_code);

ALTER TABLE ONLY public.grammar_catalog
    ADD CONSTRAINT uq_grammar_catalog_pair_name_model UNIQUE (native_language_code, learning_language_code, name, model);

ALTER TABLE ONLY public.grammar_question
    ADD CONSTRAINT uq_grammar_question_catalog_slug UNIQUE (grammar_catalog_id, slug);

ALTER TABLE ONLY public.subscription
    ADD CONSTRAINT uq_subscription_user_store UNIQUE (user_id, store);

ALTER TABLE ONLY public.trophy
    ADD CONSTRAINT uq_trophy_user_category_period_lang UNIQUE (user_id, category, period_type, period_start, language_code);

ALTER TABLE ONLY public.user_grammar_catalog
    ADD CONSTRAINT uq_user_grammar_catalog_user_pair UNIQUE (user_id, native_language_code, learning_language_code);

ALTER TABLE ONLY public.user_grammar
    ADD CONSTRAINT uq_user_grammar_user_catalog UNIQUE (user_id, grammar_catalog_id);

ALTER TABLE ONLY public.user_language_progress
    ADD CONSTRAINT uq_user_language_progress_user_lang UNIQUE (user_id, language_code);

ALTER TABLE ONLY public.user_lemma_script
    ADD CONSTRAINT uq_user_lemma_script_user_lemma_script UNIQUE (user_id, lemma_id, script_id);

ALTER TABLE ONLY public.user_skill_xp
    ADD CONSTRAINT uq_user_skill_xp_user_lang_skill UNIQUE (user_id, language_code, skill);

ALTER TABLE ONLY public.user_user
    ADD CONSTRAINT uq_user_user_pair UNIQUE (user_id1, user_id2);

ALTER TABLE ONLY public.user_device_token
    ADD CONSTRAINT user_device_token_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.user_grammar_catalog
    ADD CONSTRAINT user_grammar_catalog_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.user_grammar
    ADD CONSTRAINT user_grammar_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.user_grammar_question
    ADD CONSTRAINT user_grammar_question_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.user_grammar_read_event
    ADD CONSTRAINT user_grammar_read_event_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.user_language_progress
    ADD CONSTRAINT user_language_progress_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.user_lemma_script
    ADD CONSTRAINT user_lemma_script_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.user_notification
    ADD CONSTRAINT user_notification_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.exercise
    ADD CONSTRAINT user_practices_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.user_skill_xp
    ADD CONSTRAINT user_skill_xp_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.user_topic
    ADD CONSTRAINT user_topic_pkey PRIMARY KEY (user_id, topic_id);

ALTER TABLE ONLY public.user_user
    ADD CONSTRAINT user_user_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public."user"
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);

CREATE INDEX ix_admin_cron_run_job_type_status ON public.admin_cron_run USING btree (job_type, status);

CREATE INDEX ix_admin_cron_run_log_run_id ON public.admin_cron_run_log USING btree (run_id);

CREATE INDEX ix_admin_cron_run_started_at ON public.admin_cron_run USING btree (started_at);

CREATE INDEX ix_ai_conversation_user_id ON public.ai_conversation USING btree (user_id);

CREATE INDEX ix_ai_conversation_user_lang_updated ON public.ai_conversation USING btree (user_id, language_code, updated_at);

CREATE INDEX ix_ai_image_caption_usage_log_user_id ON public.ai_image_caption_usage_log USING btree (user_id);

CREATE INDEX ix_ai_message_conversation_id ON public.ai_message USING btree (conversation_id);

CREATE INDEX ix_card_concept_id ON public.lemma USING btree (concept_id);

CREATE INDEX ix_card_language_code ON public.lemma USING btree (language_code);

CREATE INDEX ix_card_setup_state_updated_at ON public.card_setup_state USING btree (updated_at);

CREATE INDEX ix_concept_creation_log_user_id ON public.concept_creation_log USING btree (user_id);

CREATE INDEX ix_concept_user_id ON public.concept USING btree (user_id);

CREATE INDEX ix_content_report_created_at ON public.content_report USING btree (created_at);

CREATE INDEX ix_content_report_reporter_target ON public.content_report USING btree (reported_by_user_id, target_type, target_id, created_at);

CREATE INDEX ix_content_report_status ON public.content_report USING btree (status);

CREATE INDEX ix_exercise_lesson_id ON public.exercise USING btree (lesson_id);

CREATE INDEX ix_exercise_user_lemma_script_id ON public.exercise USING btree (user_lemma_script_id);

CREATE INDEX ix_flashcard_export_log_user_id ON public.flashcard_export_log USING btree (user_id);

CREATE INDEX ix_grammar_breakdown_explanation_language_code ON public.grammar_breakdown USING btree (explanation_language_code);

CREATE INDEX ix_grammar_breakdown_lemma_id ON public.grammar_breakdown USING btree (lemma_id);

CREATE INDEX ix_grammar_catalog_learning_language_code ON public.grammar_catalog USING btree (learning_language_code);

CREATE INDEX ix_grammar_catalog_model ON public.grammar_catalog USING btree (model);

CREATE INDEX ix_grammar_catalog_native_language_code ON public.grammar_catalog USING btree (native_language_code);

CREATE INDEX ix_grammar_question_grammar_catalog_id ON public.grammar_question USING btree (grammar_catalog_id);

CREATE INDEX ix_grammar_tag_learning_language_code ON public.grammar_tag USING btree (learning_language_code);

CREATE INDEX ix_grammar_tag_lemma_id ON public.grammar_tag USING btree (lemma_id);

CREATE INDEX ix_grammar_tag_native_language_code ON public.grammar_tag USING btree (native_language_code);

CREATE INDEX ix_language_script_language_code ON public.language_script USING btree (language_code);

CREATE INDEX ix_language_script_script_id ON public.language_script USING btree (script_id);

CREATE INDEX ix_lemma_concept_id_language_code ON public.lemma USING btree (concept_id, language_code);

CREATE INDEX ix_lemma_language_code ON public.lemma USING btree (language_code);

CREATE INDEX ix_lemma_script_lemma_id ON public.lemma_script USING btree (lemma_id);

CREATE INDEX ix_lemma_script_script_id ON public.lemma_script USING btree (script_id);

CREATE INDEX ix_lesson_user_id ON public.lesson USING btree (user_id);

CREATE INDEX ix_lfd_jobs_claim ON public.lfd_jobs USING btree (queue, status, priority, run_after);

CREATE INDEX ix_lfd_jobs_finished ON public.lfd_jobs USING btree (status, finished_at);

CREATE INDEX ix_lfd_jobs_owner ON public.lfd_jobs USING btree (owner, created_at);

CREATE INDEX ix_lfd_jobs_subject ON public.lfd_jobs USING btree (subject, created_at);

CREATE INDEX ix_lfd_llm_usage_created_at ON public.lfd_llm_usage USING btree (created_at);

CREATE INDEX ix_lfd_llm_usage_user_created ON public.lfd_llm_usage USING btree (user_id, created_at);

CREATE INDEX ix_scheduled_cron_run_job_id ON public.scheduled_cron_run USING btree (job_id);

CREATE INDEX ix_scheduled_cron_run_job_started ON public.scheduled_cron_run USING btree (job_id, started_at);

CREATE UNIQUE INDEX ix_script_code ON public.script USING btree (code);

CREATE INDEX ix_subscription_store ON public.subscription USING btree (store);

CREATE INDEX ix_subscription_store_subscription_id ON public.subscription USING btree (store, store_subscription_id);

CREATE INDEX ix_subscription_user_id ON public.subscription USING btree (user_id);

CREATE INDEX ix_trophy_category ON public.trophy USING btree (category);

CREATE INDEX ix_trophy_language_code ON public.trophy USING btree (language_code);

CREATE INDEX ix_trophy_period_start ON public.trophy USING btree (period_start);

CREATE INDEX ix_trophy_period_type ON public.trophy USING btree (period_type);

CREATE INDEX ix_trophy_user_id ON public.trophy USING btree (user_id);

CREATE INDEX ix_ugre_user_ended_at ON public.user_grammar_read_event USING btree (user_id, ended_at);

CREATE INDEX ix_ugre_user_lang_ended_at ON public.user_grammar_read_event USING btree (user_id, learning_language, ended_at);

CREATE UNIQUE INDEX ix_user_device_token_token ON public.user_device_token USING btree (token);

CREATE INDEX ix_user_device_token_user_id ON public.user_device_token USING btree (user_id);

CREATE UNIQUE INDEX ix_user_email ON public."user" USING btree (email);

CREATE UNIQUE INDEX ix_user_firebase_uid ON public."user" USING btree (firebase_uid);

CREATE INDEX ix_user_grammar_catalog_user_id ON public.user_grammar_catalog USING btree (user_id);

CREATE INDEX ix_user_grammar_grammar_catalog_id ON public.user_grammar USING btree (grammar_catalog_id);

CREATE INDEX ix_user_grammar_question_answered_at ON public.user_grammar_question USING btree (answered_at);

CREATE INDEX ix_user_grammar_question_grammar_question_id ON public.user_grammar_question USING btree (grammar_question_id);

CREATE INDEX ix_user_grammar_question_user_id ON public.user_grammar_question USING btree (user_id);

CREATE INDEX ix_user_grammar_read_event_ended_at ON public.user_grammar_read_event USING btree (ended_at);

CREATE INDEX ix_user_grammar_read_event_grammar_catalog_id ON public.user_grammar_read_event USING btree (grammar_catalog_id);

CREATE INDEX ix_user_grammar_read_event_learning_language ON public.user_grammar_read_event USING btree (learning_language);

CREATE INDEX ix_user_grammar_read_event_user_id ON public.user_grammar_read_event USING btree (user_id);

CREATE INDEX ix_user_grammar_user_id ON public.user_grammar USING btree (user_id);

CREATE INDEX ix_user_language_progress_language_code ON public.user_language_progress USING btree (language_code);

CREATE INDEX ix_user_language_progress_user_id ON public.user_language_progress USING btree (user_id);

CREATE INDEX ix_user_lemma_script_lemma_id ON public.user_lemma_script USING btree (lemma_id);

CREATE INDEX ix_user_lemma_script_next_review_at ON public.user_lemma_script USING btree (next_review_at);

CREATE INDEX ix_user_lemma_script_script_id ON public.user_lemma_script USING btree (script_id);

CREATE INDEX ix_user_lemma_script_user_id ON public.user_lemma_script USING btree (user_id);

CREATE INDEX ix_user_skill_xp_language_code ON public.user_skill_xp USING btree (language_code);

CREATE INDEX ix_user_skill_xp_skill ON public.user_skill_xp USING btree (skill);

CREATE INDEX ix_user_skill_xp_user_id ON public.user_skill_xp USING btree (user_id);

CREATE INDEX ix_user_topic_topic_id_liked ON public.user_topic USING btree (topic_id, liked);

CREATE INDEX ix_user_topic_topic_id_shared ON public.user_topic USING btree (topic_id, shared);

CREATE INDEX ix_user_topic_topic_id_subscribed ON public.user_topic USING btree (topic_id, subscribed);

CREATE INDEX ix_user_user_relationship_type ON public.user_user USING btree (relationship_type);

CREATE INDEX ix_user_user_user_id1 ON public.user_user USING btree (user_id1);

CREATE INDEX ix_user_user_user_id2 ON public.user_user USING btree (user_id2);

CREATE UNIQUE INDEX ix_user_username ON public."user" USING btree (username);

CREATE UNIQUE INDEX uq_grammar_tag_one_primary_per_pair ON public.grammar_tag USING btree (lemma_id, native_language_code, learning_language_code) WHERE is_primary;

CREATE UNIQUE INDEX uq_language_script_default_per_language ON public.language_script USING btree (language_code) WHERE (is_default = true);

CREATE UNIQUE INDEX uq_language_script_pronunciation_per_language ON public.language_script USING btree (language_code) WHERE (is_pronunciation = true);

CREATE UNIQUE INDEX uq_lfd_jobs_active_dedupe ON public.lfd_jobs USING btree (dedupe_key) WHERE ((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying])::text[]));

ALTER TABLE ONLY public.ai_conversation
    ADD CONSTRAINT ai_conversation_language_code_fkey FOREIGN KEY (language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.ai_conversation
    ADD CONSTRAINT ai_conversation_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.ai_image_caption_usage_log
    ADD CONSTRAINT ai_image_caption_usage_log_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.ai_message
    ADD CONSTRAINT ai_message_conversation_id_fkey FOREIGN KEY (conversation_id) REFERENCES public.ai_conversation(id);

ALTER TABLE ONLY public.app_setting
    ADD CONSTRAINT app_setting_updated_by_user_id_fkey FOREIGN KEY (updated_by_user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.concept_creation_log
    ADD CONSTRAINT concept_creation_log_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.concept_topic
    ADD CONSTRAINT concept_topic_concept_id_fkey FOREIGN KEY (concept_id) REFERENCES public.concept(id);

ALTER TABLE ONLY public.concept_topic
    ADD CONSTRAINT concept_topic_topic_id_fkey FOREIGN KEY (topic_id) REFERENCES public.topic(id);

ALTER TABLE ONLY public.concept
    ADD CONSTRAINT concept_updated_by_user_id_fkey FOREIGN KEY (updated_by_user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.concept
    ADD CONSTRAINT concept_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.content_report
    ADD CONSTRAINT content_report_lemma_source_id_fkey FOREIGN KEY (lemma_source_id) REFERENCES public.lemma(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.content_report
    ADD CONSTRAINT content_report_lemma_target_id_fkey FOREIGN KEY (lemma_target_id) REFERENCES public.lemma(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.content_report
    ADD CONSTRAINT content_report_owned_by_user_id_fkey FOREIGN KEY (owned_by_user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.content_report
    ADD CONSTRAINT content_report_reported_by_user_id_fkey FOREIGN KEY (reported_by_user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.exercise
    ADD CONSTRAINT exercise_lesson_id_fkey FOREIGN KEY (lesson_id) REFERENCES public.lesson(id);

ALTER TABLE ONLY public.exercise
    ADD CONSTRAINT exercise_user_lemma_script_id_fkey FOREIGN KEY (user_lemma_script_id) REFERENCES public.user_lemma_script(id);

ALTER TABLE ONLY public.flashcard_export_log
    ADD CONSTRAINT flashcard_export_log_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.grammar_breakdown
    ADD CONSTRAINT grammar_breakdown_explanation_language_code_fkey FOREIGN KEY (explanation_language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.grammar_breakdown
    ADD CONSTRAINT grammar_breakdown_lemma_id_fkey FOREIGN KEY (lemma_id) REFERENCES public.lemma(id);

ALTER TABLE ONLY public.grammar_catalog
    ADD CONSTRAINT grammar_catalog_learning_language_code_fkey FOREIGN KEY (learning_language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.grammar_catalog
    ADD CONSTRAINT grammar_catalog_native_language_code_fkey FOREIGN KEY (native_language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.grammar_question
    ADD CONSTRAINT grammar_question_grammar_catalog_id_fkey FOREIGN KEY (grammar_catalog_id) REFERENCES public.grammar_catalog(id);

ALTER TABLE ONLY public.grammar_tag
    ADD CONSTRAINT grammar_tag_grammar_catalog_id_fkey FOREIGN KEY (grammar_catalog_id) REFERENCES public.grammar_catalog(id);

ALTER TABLE ONLY public.grammar_tag
    ADD CONSTRAINT grammar_tag_learning_language_code_fkey FOREIGN KEY (learning_language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.grammar_tag
    ADD CONSTRAINT grammar_tag_lemma_id_fkey FOREIGN KEY (lemma_id) REFERENCES public.lemma(id);

ALTER TABLE ONLY public.grammar_tag
    ADD CONSTRAINT grammar_tag_native_language_code_fkey FOREIGN KEY (native_language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.language_script
    ADD CONSTRAINT language_script_language_code_fkey FOREIGN KEY (language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.language_script
    ADD CONSTRAINT language_script_script_id_fkey FOREIGN KEY (script_id) REFERENCES public.script(id);

ALTER TABLE ONLY public.lemma
    ADD CONSTRAINT lemma_concept_id_fkey FOREIGN KEY (concept_id) REFERENCES public.concept(id);

ALTER TABLE ONLY public.lemma
    ADD CONSTRAINT lemma_language_code_fkey FOREIGN KEY (language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.lemma_script
    ADD CONSTRAINT lemma_script_lemma_id_fkey FOREIGN KEY (lemma_id) REFERENCES public.lemma(id);

ALTER TABLE ONLY public.lemma_script
    ADD CONSTRAINT lemma_script_script_id_fkey FOREIGN KEY (script_id) REFERENCES public.script(id);

ALTER TABLE ONLY public.lemma
    ADD CONSTRAINT lemma_updated_by_user_id_fkey FOREIGN KEY (updated_by_user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.lemma_word
    ADD CONSTRAINT lemma_word_lemma_id_fkey FOREIGN KEY (lemma_id) REFERENCES public.lemma(id);

ALTER TABLE ONLY public.lesson
    ADD CONSTRAINT lesson_learning_language_fkey FOREIGN KEY (learning_language) REFERENCES public.languages(code);

ALTER TABLE ONLY public.lesson
    ADD CONSTRAINT lesson_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.subscription
    ADD CONSTRAINT subscription_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.trophy
    ADD CONSTRAINT trophy_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_device_token
    ADD CONSTRAINT user_device_token_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_grammar_catalog
    ADD CONSTRAINT user_grammar_catalog_learning_language_code_fkey FOREIGN KEY (learning_language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.user_grammar_catalog
    ADD CONSTRAINT user_grammar_catalog_native_language_code_fkey FOREIGN KEY (native_language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.user_grammar_catalog
    ADD CONSTRAINT user_grammar_catalog_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_grammar
    ADD CONSTRAINT user_grammar_grammar_catalog_id_fkey FOREIGN KEY (grammar_catalog_id) REFERENCES public.grammar_catalog(id);

ALTER TABLE ONLY public.user_grammar_question
    ADD CONSTRAINT user_grammar_question_grammar_question_id_fkey FOREIGN KEY (grammar_question_id) REFERENCES public.grammar_question(id);

ALTER TABLE ONLY public.user_grammar_question
    ADD CONSTRAINT user_grammar_question_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_grammar_read_event
    ADD CONSTRAINT user_grammar_read_event_grammar_catalog_id_fkey FOREIGN KEY (grammar_catalog_id) REFERENCES public.grammar_catalog(id);

ALTER TABLE ONLY public.user_grammar_read_event
    ADD CONSTRAINT user_grammar_read_event_learning_language_fkey FOREIGN KEY (learning_language) REFERENCES public.languages(code);

ALTER TABLE ONLY public.user_grammar_read_event
    ADD CONSTRAINT user_grammar_read_event_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_grammar
    ADD CONSTRAINT user_grammar_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_language_progress
    ADD CONSTRAINT user_language_progress_language_code_fkey FOREIGN KEY (language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.user_language_progress
    ADD CONSTRAINT user_language_progress_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_lemma_script
    ADD CONSTRAINT user_lemma_script_lemma_id_fkey FOREIGN KEY (lemma_id) REFERENCES public.lemma(id);

ALTER TABLE ONLY public.user_lemma_script
    ADD CONSTRAINT user_lemma_script_script_id_fkey FOREIGN KEY (script_id) REFERENCES public.script(id);

ALTER TABLE ONLY public.user_lemma_script
    ADD CONSTRAINT user_lemma_script_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_notification
    ADD CONSTRAINT user_notification_actor_user_id_fkey FOREIGN KEY (actor_user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_notification
    ADD CONSTRAINT user_notification_concept_id_fkey FOREIGN KEY (concept_id) REFERENCES public.concept(id);

ALTER TABLE ONLY public.user_notification
    ADD CONSTRAINT user_notification_topic_id_fkey FOREIGN KEY (topic_id) REFERENCES public.topic(id);

ALTER TABLE ONLY public.user_notification
    ADD CONSTRAINT user_notification_trophy_id_fkey FOREIGN KEY (trophy_id) REFERENCES public.trophy(id);

ALTER TABLE ONLY public.user_notification
    ADD CONSTRAINT user_notification_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_skill_xp
    ADD CONSTRAINT user_skill_xp_language_code_fkey FOREIGN KEY (language_code) REFERENCES public.languages(code);

ALTER TABLE ONLY public.user_skill_xp
    ADD CONSTRAINT user_skill_xp_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_topic
    ADD CONSTRAINT user_topic_share_requested_by_user_id_fkey FOREIGN KEY (share_requested_by_user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_topic
    ADD CONSTRAINT user_topic_topic_id_fkey FOREIGN KEY (topic_id) REFERENCES public.topic(id);

ALTER TABLE ONLY public.user_topic
    ADD CONSTRAINT user_topic_user_id_fkey FOREIGN KEY (user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_user
    ADD CONSTRAINT user_user_action_user_id_fkey FOREIGN KEY (action_user_id) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_user
    ADD CONSTRAINT user_user_user_id1_fkey FOREIGN KEY (user_id1) REFERENCES public."user"(id);

ALTER TABLE ONLY public.user_user
    ADD CONSTRAINT user_user_user_id2_fkey FOREIGN KEY (user_id2) REFERENCES public."user"(id);
