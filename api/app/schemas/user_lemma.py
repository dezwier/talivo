"""
Backward-compatible import path for user lemma-script stats schemas.
"""

from app.schemas import user_lemma_script as _uls

LanguageStat = _uls.LanguageStat
SummaryStatsResponse = _uls.SummaryStatsResponse
LeitnerBinData = _uls.LeitnerBinData
LeitnerDistributionResponse = _uls.LeitnerDistributionResponse
PracticeDailyData = _uls.PracticeDailyData
LanguagePracticeData = _uls.LanguagePracticeData
PracticeDailyResponse = _uls.PracticeDailyResponse
ExerciseDailyData = _uls.ExerciseDailyData
LanguageExerciseData = _uls.LanguageExerciseData
ExercisesDailyResponse = _uls.ExercisesDailyResponse

__all__ = [
    "LanguageStat",
    "SummaryStatsResponse",
    "LeitnerBinData",
    "LeitnerDistributionResponse",
    "PracticeDailyData",
    "LanguagePracticeData",
    "PracticeDailyResponse",
    "ExerciseDailyData",
    "LanguageExerciseData",
    "ExercisesDailyResponse",
]

