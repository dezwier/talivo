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
  ('image_prefill', false, '0 9 * * 0', '{"max_items": 100, "topics": null, "dry_run": false}', now()),
  ('course_catalog', false, '0 2 * * *', '{"pairs": null, "native": null, "learning": null, "max_pairs": 1, "older": false, "dry_run": false}', now()),
  ('theory_cards', false, '0 3 * * *', '{"pairs": null, "native": null, "learning": null, "max_cards": 100, "overwrite": false}', now()),
  ('theory_images', false, '30 4 * * *', '{"pairs": null, "native": null, "learning": null, "max_images": 100, "rerun": false}', now())
on conflict (job_id) do update set enabled = false, updated_at = now();
commit;
