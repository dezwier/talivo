-- Runs on staging's copy of production before anything uses it (make staging-refresh,
-- learnfromdata shared/deploy/README.md "Staging"): nothing in staging may reach a real user
-- or act on a real account. Fails the refresh if a statement fails.
begin;
-- No push notifications to real phones.
delete from user_device_token;
-- Production's queued and running jobs don't run a second time (OpenAI costs, duplicate writes).
delete from lfd_jobs;
-- Disable all copied schedules, preserving their parameters. The staging
-- runner also disables YAML defaults, including jobs with no settings row.
update lfd_cron_settings set enabled = false, updated_at = now() where enabled;
commit;
