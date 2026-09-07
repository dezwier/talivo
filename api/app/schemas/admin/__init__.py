"""Admin API request/response schemas.
Split by domain; this barrel keeps ``app.schemas.admin`` importable.
"""

from app.schemas.admin.analytics import (
    DailyCountBucket,
    ConceptsOverTimeResponse,
    ExercisesOverTimeResponse,
    ExercisesByHourBucket,
    ExercisesByHourResponse,
    ExerciseDimensionsLanguageRow,
    ExerciseDimensionsResponse,
    UserDimensionsResponse,
    LanguageCatalogRow,
    LanguageCatalogResponse,
    UsersOverTimeResponse,
)

from app.schemas.admin.users import (
    UserAdminListItem,
    UserAdminListResponse,
    UserAdminUpdateRequest,
)

from app.schemas.admin.lemmas import (
    LanguageCountRow,
    LemmasByLanguageResponse,
    EntryKindCountRow,
    EntryKindDistributionResponse,
)

from app.schemas.admin.grammar import (
    GrammarLemmaDimensionsLanguageRow,
    GrammarLemmaDimensionsResponse,
    GrammarFeatureLemmaCountRow,
    GrammarFeatureLemmaCountsResponse,
    GrammarFeatureReadTotalRow,
    GrammarFeatureReadTotalsResponse,
    GrammarPairOverviewLanguageRow,
    GrammarPairOverviewRow,
    GrammarPairOverviewResponse,
)

from app.schemas.admin.content_reports import (
    ContentReportAdminItem,
    ContentReportListResponse,
    ContentReportDimensionsResponse,
    ContentReportPatchRequest,
    ContentReportPatchResponse,
)

from app.schemas.admin.concepts import (
    ConceptAdminTopicSummary,
    ConceptAdminTopicListResponse,
    ConceptAdminLemmaSummary,
    ConceptAdminListItem,
    ConceptAdminListResponse,
    ConceptAdminUpdateRequest,
    ConceptAdminUpdateResponse,
    ConceptAdminRegenerateImageResponse,
    ConceptAdminDimensionsResponse,
)

from app.schemas.admin.cron_runs import (
    AdminCronJobType,
    AdminCronRunStatus,
    AdminCronRunStartRequest,
    AdminCronRunResponse,
    AdminCronRunListResponse,
    AdminCronRunLogsResponse,
)

from app.schemas.admin.ops import (
    AdminOpsQueueCounts,
    AdminOpsPoolSnapshot,
    AdminOpsPostgresSnapshot,
    AdminOpsTraffic,
    AdminOpsHotPathStats,
    AdminOpsHint,
    AdminOpsResponse,
    AdminOpsCronRun,
    AdminOpsCronHistoryJob,
    AdminOpsCronHistoryResponse,
)

__all__ = [
    "AdminCronJobType",
    "AdminCronRunListResponse",
    "AdminCronRunStatus",
    "AdminCronRunLogsResponse",
    "AdminCronRunResponse",
    "AdminCronRunStartRequest",
    "AdminOpsCronHistoryJob",
    "AdminOpsCronHistoryResponse",
    "AdminOpsCronRun",
    "AdminOpsHint",
    "AdminOpsHotPathStats",
    "AdminOpsPoolSnapshot",
    "AdminOpsPostgresSnapshot",
    "AdminOpsQueueCounts",
    "AdminOpsResponse",
    "AdminOpsTraffic",
    "ConceptAdminDimensionsResponse",
    "ConceptAdminLemmaSummary",
    "ConceptAdminListItem",
    "ConceptAdminListResponse",
    "ConceptAdminRegenerateImageResponse",
    "ConceptAdminTopicListResponse",
    "ConceptAdminTopicSummary",
    "ConceptAdminUpdateRequest",
    "ConceptAdminUpdateResponse",
    "ConceptsOverTimeResponse",
    "ContentReportAdminItem",
    "ContentReportDimensionsResponse",
    "ContentReportListResponse",
    "ContentReportPatchRequest",
    "ContentReportPatchResponse",
    "DailyCountBucket",
    "EntryKindCountRow",
    "EntryKindDistributionResponse",
    "ExerciseDimensionsLanguageRow",
    "ExerciseDimensionsResponse",
    "ExercisesByHourBucket",
    "ExercisesByHourResponse",
    "ExercisesOverTimeResponse",
    "GrammarFeatureLemmaCountRow",
    "GrammarFeatureLemmaCountsResponse",
    "GrammarFeatureReadTotalRow",
    "GrammarFeatureReadTotalsResponse",
    "GrammarLemmaDimensionsLanguageRow",
    "GrammarLemmaDimensionsResponse",
    "GrammarPairOverviewLanguageRow",
    "GrammarPairOverviewResponse",
    "GrammarPairOverviewRow",
    "LanguageCatalogResponse",
    "LanguageCatalogRow",
    "LanguageCountRow",
    "LemmasByLanguageResponse",
    "UserAdminListItem",
    "UserAdminListResponse",
    "UserAdminUpdateRequest",
    "UserDimensionsResponse",
    "UsersOverTimeResponse",
]
