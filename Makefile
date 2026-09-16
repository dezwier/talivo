SHELL := /bin/bash

.PHONY: help api-install api-test app-test app-integration-test admin-install admin-lint admin-test admin-build marketing-install marketing-build learnfromdata-install learnfromdata-build test-all lint-all run-api run-app run-admin run-marketing run-learnfromdata hotspot-check hotspot-baseline layering-check

help:
	@echo "Available targets:"
	@echo "  api-install    Install backend dependencies"
	@echo "  api-test       Run backend pytest suite"
	@echo "  app-test       Run Flutter tests"
	@echo "  app-integration-test  Run Flutter integration_test smoke"
	@echo "  admin-install  Install admin-web npm dependencies"
	@echo "  admin-lint     Run admin-web lint"
	@echo "  admin-test     Run admin-web Vitest"
	@echo "  admin-build    Run admin-web build"
	@echo "  marketing-install  Install marketing-web npm dependencies"
	@echo "  marketing-build    Run marketing-web build"
	@echo "  learnfromdata-install  Install learnfromdata-web npm dependencies"
	@echo "  learnfromdata-build    Run learnfromdata-web build"
	@echo "  test-all       Run backend + Flutter tests + admin Vitest"
	@echo "  lint-all       Run admin-web lint, hotspot and layering checks"
	@echo "  run-api        Start FastAPI dev server"
	@echo "  run-app        Start Flutter app"
	@echo "  run-admin      Start admin-web dev server"
	@echo "  run-marketing  Start marketing-web dev server"
	@echo "  run-learnfromdata  Start learnfromdata-web dev server"
	@echo "  hotspot-check  Validate file sizes against scripts/hotspot_allowlist.json"
	@echo "  hotspot-baseline  Re-record current sizes in the hotspot allowlist"
	@echo "  layering-check Enforce the Flutter layering/naming rules in AGENTS.md"

api-install:
	cd api && python -m pip install --upgrade pip && pip install -r requirements.txt -r requirements-dev.txt

api-test:
	cd api && pytest tests/ -v --cov=app --cov-report=term-missing --cov-fail-under=46

app-test:
	cd app && flutter test

app-integration-test:
	cd app && flutter test -d flutter-tester integration_test/

admin-install:
	cd admin-web && npm install

admin-lint:
	cd admin-web && npm run lint

admin-test:
	cd admin-web && npm test

admin-build:
	cd admin-web && npm run build

marketing-install:
	cd marketing-web && npm install

marketing-build:
	cd marketing-web && npm run build

learnfromdata-install:
	cd learnfromdata-web && npm install

learnfromdata-build:
	cd learnfromdata-web && npm run build

test-all: api-test app-test admin-test

lint-all: admin-lint hotspot-check layering-check

run-api:
	cd api && uvicorn app.main:app --reload

run-app:
	cd app && flutter run

run-admin:
	cd admin-web && npm run dev

run-marketing:
	cd marketing-web && npm run dev

run-learnfromdata:
	cd learnfromdata-web && npm run dev

hotspot-check:
	python scripts/check_hotspots.py

hotspot-baseline:
	python scripts/check_hotspots.py --baseline

layering-check:
	python scripts/check_flutter_layering.py
