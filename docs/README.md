# Talivo Documentation

This directory contains comprehensive documentation for the Talivo project, including data models, API flows, and architecture diagrams.

## Documentation Structure

- **[Data Model](./data-model.md)** - Complete database schema documentation
- **[API Documentation](./api-documentation.md)** - API endpoints and request/response schemas
- **[Architecture](./architecture.md)** - System architecture and component interactions
- **[Refactor Boundaries](./refactor-boundaries.md)** - Layer contracts for extraction PRs
- **[Refactor Hotspots](./refactor-roadmap-hotspots.md)** - Ranked large-file/coupling hotspots
- **[API Flows](./api-flows.md)** - Sequence diagrams showing frontend-to-backend interactions
- **[Development Guide](./development.md)** - Setup and development workflows
- **[Media (R2)](./media-r2.md)** - Concept images / lemma audio: bytes in R2, index in Postgres, no `/data/assets`
- **[Scaling on Railway](./scaling-railway.md)** - Replicas, worker, DB connections, and resource limits
- **[App Store / Apple Developer Setup](./app-store-apple-developer-setup.md)** - Bundle ID, App ID, and Sign in with Apple
- **[Play Store / Android release](./play-store-android-release.md)** - Signing, AAB build, and publishing Talivo to Google Play
- **[UGC Safety Checklist](./ugc-safety-checklist.md)** - Operational checklist for trust, safety, and moderation readiness
- **[Talivo public URLs](./talivo-web-deployment.md)** - canonical pages on `learnfromdata.ai/talivo`; keep `talivo.org` as 301s for shipped paywall links
- **[Learn from Data Web Deployment](./learnfromdata-web-deployment.md)** - `learnfromdata.ai` studio + Talivo + Mesozoica hosting
- **[Terms and Conditions](../app/docs/policies/terms-and-conditions.md)** - Canonical in-app Terms chapter
- **[Community Guidelines](../app/docs/policies/community-guidelines.md)** - Canonical in-app UGC behavior rules
- **[Privacy Policy](../app/docs/policies/privacy-policy.md)** - Canonical in-app privacy policy
- **[Data and Account Deletion](../app/docs/policies/data-and-account-deletion.md)** - Canonical in-app deletion policy
- **[Delete Account](../app/docs/policies/delete-account.md)** - Canonical account deletion instructions
- **[Delete Data (Keep Account)](../app/docs/policies/delete-data.md)** - Canonical data deletion instructions

## Canonical Documentation Map

Use one canonical document per concern to avoid drift and documentation sprawl:

- `architecture.md`: repository structure and layer boundaries
- `media-r2.md`: object storage, media URLs, volume unmount, API replica gate
- `api-flows.md`: request/response sequence examples
- `refactor-boundaries.md`: extraction rules and layer contracts
- `refactor-roadmap-hotspots.md`: ranked hotspot backlog
- `api-documentation.md` and FastAPI `/docs`: endpoint contract reference

If a section overlaps with another canonical doc, keep only a brief summary and link out.

Canonical policy markdown for the app lives in:

`app/docs/policies/`

and is synced into app assets with:

`cd app && dart run tool/sync_policy_docs.dart`

## Keeping Documentation Up to Date

### Automated Tools

1. **ERD Generation**: The ERD is manually maintained in `api/ERD.md`. To update:
   - Modify the Mermaid diagram when schema changes
   - Run `python api/scripts/validate_erd.py` to check consistency

2. **API Documentation**: 
   - FastAPI automatically generates Swagger docs at `/docs` and ReDoc at `/redoc`
   - These are always up-to-date with the code
   - Access them when the API server is running

3. **Schema Validation**:
   - Run `python api/scripts/validate_schemas.py` to ensure models match schemas

### Manual Updates Required

- `architecture.md` when folder boundaries or ownership seams change
- `media-r2.md` when R2 keys, mtime columns, `/assets`, or replica gates change
- `api-flows.md` when user-visible request sequences change
- `refactor-roadmap-hotspots.md` when hotspot priorities change
- `development.md` when setup/dev commands change

## Viewing Documentation

- **Mermaid Diagrams**: View in GitHub, VS Code with Mermaid extension, or [Mermaid Live Editor](https://mermaid.live)
- **API Docs**: Start the API server and visit `http://localhost:8000/docs`
- **Markdown**: View in any Markdown viewer or GitHub

