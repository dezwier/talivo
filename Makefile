SHELL := /bin/bash

.PHONY: help api-install api-test app-test app-integration-test test-all lint-all run-api run-app run-app-prod phone phone-prod ios android release patch minor major beta secrets shared status promote rollback staging-refresh hotspot-check hotspot-baseline layering-check prepush lint-fix hooks

help:
	@echo "Available targets:"
	@echo "  api-install    Install backend dependencies"
	@echo "  api-test       Run backend pytest suite"
	@echo "  app-test       Run Flutter tests"
	@echo "  app-integration-test  Run Flutter integration_test smoke"
	@echo "  test-all       Run backend + Flutter tests"
	@echo "  lint-all       Run hotspot and layering checks"
	@echo "  run-api        Start FastAPI dev server"
	@echo "  run-app        Start Flutter app (debug, against the staging API; keys from app/.dart_defines.json)"
	@echo "  run-app-prod   Same, against the production API"
	@echo "  phone          Release build on the connected phone (learnfromdata shared/deploy)"
	@echo "  ios            IPA for TestFlight"
	@echo "  android        App Bundle for Google Play"
	@echo "  release        Tag main with the next version and push it; CI releases it (also: minor, major, beta)"
	@echo "  hotspot-check  Validate file sizes against hotspot_allowlist.json"
	@echo "  hotspot-baseline  Re-record current sizes in the hotspot allowlist"
	@echo "  prepush        File sizes and lint on what is committed, as CI runs them (the pre-push hook)"
	@echo "  lint-fix       Sort imports and fix what ruff can in api/"
	@echo "  hooks          Run make prepush on every git push"
	@echo "  layering-check Enforce the Flutter layering/naming rules in AGENTS.md"

api-install:
	cd api && python -m pip install --upgrade pip && pip install -r requirements.txt -r requirements-dev.txt

api-test:
	cd api && pytest tests/ -v --cov=app --cov-report=term-missing --cov-fail-under=46

app-test:
	cd app && flutter test

app-integration-test:
	cd app && flutter test -d flutter-tester integration_test/

test-all: api-test app-test

lint-all: hotspot-check layering-check

run-api:
	cd api && uvicorn app.main:app --reload

# Debug against the staging API (Railway environment staging, deploys development); run-app-prod: against production.
STAGING_API ?= https://fastapi-backend-staging-49338b0c.up.railway.app
run-app:
	cd app && flutter run --dart-define-from-file=.dart_defines.json --dart-define=API_BASE_URL=$(STAGING_API)

run-app-prod:
	cd app && flutter run --dart-define-from-file=.dart_defines.json

# learnfromdata/shared/deploy, next to this repo.
DEPLOY ?= ../learnfromdata/shared/deploy/deploy

# In `make release ios|android` those words pick the store; they don't build.
# make phone: this checkout (development) against staging; make phone-prod: main against production.
phone ios android:
	$(if $(filter release,$(MAKECMDGOALS)),@:,cd app && $(if $(filter phone,$@),API_BASE_URL=$(STAGING_API) )$(abspath $(DEPLOY)) $@)

phone-prod:
	cd app && $(abspath $(DEPLOY)) phone-prod

# make release [patch|minor|major] [ios|android] [beta]: tag main (a beta: development) with the next version and push the tag; GitHub Actions then releases it
# (to both stores, or only the one named).
release:
	cd app && $(abspath $(DEPLOY)) bump $(filter patch minor major ios android beta,$(MAKECMDGOALS))

patch minor major beta:
	@:

# The release secrets on GitHub, from files on this Mac (learnfromdata shared/deploy/README.md).
secrets:
	cd app && $(abspath $(DEPLOY)) secrets

# Every learnfromdata package on one commit, the latest on GitHub (learnfromdata shared/deploy/README.md);
# make shared status: the commits in use.
shared:
	$(abspath $(DEPLOY)) shared $(filter status,$(MAKECMDGOALS))

# Backend to production: Railway's production environment deploys main, not development
# (learnfromdata shared/deploy/README.md). make promote: development, once its checks passed;
# make promote status: what development has that main lacks; make rollback SHA=<commit>.
promote:
	$(abspath $(DEPLOY)) promote $(filter status,$(MAKECMDGOALS))

rollback:
	$(abspath $(DEPLOY)) rollback $(SHA)

# Staging gets a scrubbed copy of production: database (api/scripts/staging_scrub.sql runs on it), media
# bucket, then api redeploys so its migrations run on the copy (learnfromdata shared/deploy/README.md).
staging-refresh:
	RAILWAY_PROJECT=5c0c57fd-3d88-4614-976e-9081d3026e4a STAGING_SCRUB=api/scripts/staging_scrub.sql STAGING_REDEPLOY="api" \
	STAGING_MEDIA_SERVICE="api" $(abspath $(DEPLOY)) staging-refresh

status:
	@:

# File-size budget (learnfromdata shared/ci/check_hotspots.py; CI runs it too): no file past its cap,
# known big ones in hotspot_allowlist.json may not grow. After a split: make hotspot-baseline.
HOTSPOTS ?= ../learnfromdata/shared/ci/check_hotspots.py
hotspot-check:
	python3 $(HOTSPOTS)

hotspot-baseline:
	python3 $(HOTSPOTS) --baseline

# The fast part of CI before a push (learnfromdata shared/ci/prepush): file sizes and lint on what is
# committed. make hooks runs it on every git push; make lint-fix sorts imports in the working tree.
PREPUSH ?= ../learnfromdata/shared/ci/prepush
prepush:
	$(PREPUSH)

lint-fix:
	$(PREPUSH) fix

hooks:
	$(PREPUSH) install

layering-check:
	python scripts/check_flutter_layering.py
