"""Admin API request/response schemas.
Split by domain; this barrel keeps ``app.schemas.admin`` importable.
"""

from app.schemas.admin.analytics import (
    DailyCountBucket,
    ExerciseDimensionsLanguageRow,
    ExerciseDimensionsResponse,
    ExercisesByHourBucket,
    ExercisesByHourResponse,
    ExercisesOverTimeResponse,
    LanguageCatalogResponse,
    LanguageCatalogRow,
)
from app.schemas.admin.concepts import (
    ConceptAdminRegenerateImageResponse,
    ConceptAdminTopicListResponse,
    ConceptAdminTopicSummary,
    ConceptAdminUpdateRequest,
    ConceptAdminUpdateResponse,
)
from app.schemas.admin.cron_runs import (
    AdminCronJobType,
    AdminCronRunListResponse,
    AdminCronRunLogsResponse,
    AdminCronRunResponse,
    AdminCronRunStartRequest,
    AdminCronRunStatus,
)
from app.schemas.admin.grammar import (
    GrammarFeatureLemmaCountRow,
    GrammarFeatureLemmaCountsResponse,
    GrammarFeatureReadTotalRow,
    GrammarFeatureReadTotalsResponse,
    GrammarLemmaDimensionsLanguageRow,
    GrammarLemmaDimensionsResponse,
    GrammarPairOverviewLanguageRow,
    GrammarPairOverviewResponse,
    GrammarPairOverviewRow,
    GuideStates,
)

__all__ = [
    "AdminCronJobType",
    "AdminCronRunListResponse",
    "AdminCronRunStatus",
    "AdminCronRunLogsResponse",
    "AdminCronRunResponse",
    "AdminCronRunStartRequest",
    "ConceptAdminRegenerateImageResponse",
    "ConceptAdminTopicListResponse",
    "ConceptAdminTopicSummary",
    "ConceptAdminUpdateRequest",
    "ConceptAdminUpdateResponse",
    "DailyCountBucket",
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
    "GuideStates",
    "LanguageCatalogResponse",
    "LanguageCatalogRow",
]
