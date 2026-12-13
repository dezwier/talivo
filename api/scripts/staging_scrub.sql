-- Runs on staging's copy of production before anything uses it (make staging-refresh,
-- learnfromdata shared/deploy/README.md "Staging"): nothing in staging may reach a real user
-- or act on a real account. Fails the refresh if a statement fails.
begin;
-- No push notifications to real phones.
delete from user_device_token;
-- Production's queued and running jobs don't run a second time (OpenAI costs, duplicate writes).
delete from lfd_jobs;
-- The scheduled jobs that fill data through paid APIs (OpenAI) stay off: the next refresh brings
-- production's data anyway, so staging would pay for the same work twice. Switch one on in staging's
-- admin (Ops) to test it; a refresh switches it off again.
-- A row is the admin's setting for a job (lfd_cron_settings); production's schedule and params are kept.
insert into lfd_cron_settings (job_id, enabled, schedule, params, updated_at) values
  ('lemma_prefill', false, '0 1 * * *', '{"max_items": 200, "languages": null, "topics": ["^A1(\\.\\d+)? Vocab$"], "dry_run": false}', now()),
  ('grammar_breakdown_prefill', false, '0 6 * * *', '{"max_items": 200, "languages": null, "topics": null, "topics_only": false, "dry_run": false}', now()),
  ('grammar_catalog', false, '0 2 * * *', '{"overwrite": false, "pairs": null, "native": null, "learning": null, "count": 100, "max_pairs": 1, "dry_run": false}', now()),
  ('grammar_articles', false, '0 3 * * *', '{"overwrite": false, "rerun": false, "pairs": null, "native": null, "learning": null, "max_features": null, "max_pairs": 20}', now()),
  ('grammar_article_quiz', false, '0 4 * * *', '{"overwrite": false, "pairs": null, "native": null, "learning": null, "max_features": null, "max_pairs": 20}', now()),
  ('image_prefill', false, '0 9 * * 0', '{"max_items": 100, "topics": null, "dry_run": false}', now()),
  ('grammar_import', false, '0 4 * * 0', '{"overwrite": false, "pairs": null, "native": null, "learning": null}', now()),
  ('grammar_tag_lemmas', false, '0 5 * * 0', '{"overwrite": false, "pairs": null, "native": null, "learning": null}', now())
on conflict (job_id) do update set enabled = false, updated_at = now();
commit;
