# Refactor Boundary Contracts

This file codifies strict boundaries for extraction PRs so large modules can be split safely.

## Backend (FastAPI) Contracts

- `api/v1/endpoints/*`: transport only (HTTP parsing, auth context, response mapping, status codes).
- `services/*`: business rules, cross-model policies, and transactional workflows.
- `schemas/*`: request/response contracts only; no persistence logic.
- `models/*`: persistence mapping only; no endpoint-level branching.

### Backend PR checklist

- Endpoint functions call service helpers for multi-step workflows.
- Endpoint files do not add new DB transaction orchestration unless unavoidable.
- Side-effect order is unchanged in refactor-only PRs.

## Flutter Contracts

- `presentation/screens/*_state.dart`: widget lifecycle + wiring only.
- `presentation/controllers/*` and `presentation/screens/helpers/*`: async orchestration and state transitions.
- `data/*`: network/storage transport + parsing.
- `domain/*`: value objects/entities and non-UI rules.

### Flutter PR checklist

- Screen state classes avoid introducing new API calls directly.
- Long async flows move to helper/coordinator classes.
- Stateful widgets delegate derived logic to reusable helpers/widgets.

## Rollout Rule

- Refactor-only PRs must keep endpoint routes, payload shapes, and visible app behavior unchanged.
- Any intentional behavior change must be isolated into a follow-up PR.
