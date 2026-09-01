import { useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { adminQueryKeys } from "../../../lib/adminQueryKeys";
import {
  getGrammarFeatureLemmaCounts,
  getGrammarFeatureReadStats,
  getGrammarLemmaDimensions,
  getGrammarPairOverview,
} from "../../../lib/contracts/adminLearnAnalyticsContract";
import type { GrammarPairOverviewRow } from "../../../lib/contracts/adminLearnAnalyticsContract";
import {
  chartLanguageFeatureGroupColors,
  chartTheme,
} from "../../../lib/chartTheme";
import {
  buildLanguageFeatureBarConfig,
  buildLanguageFeatureReadBarConfig,
  buildLanguageFeatureSortedChartContext,
  errMessage,
  type LanguageFeatureReadMetric,
  type LanguageFeatureXSort,
} from "../../learn/learnTabHelpers";

export type GuidesPairSortKey =
  | "pair"
  | "user_count"
  | "read_count"
  | "lesson_count"
  | "article_count"
  | "quiz_article_count"
  | "quiz_question_count";

export function useGuidesAnalytics(chartForegroundColor: string) {
  const [selectedCefr, setSelectedCefr] = useState<string[]>([]);
  const [selectedNative, setSelectedNative] = useState<string[]>([]);
  const [selectedLearning, setSelectedLearning] = useState<string[]>([]);
  const [selectedModels, setSelectedModels] = useState<string[]>([]);
  const [selectedPairKey, setSelectedPairKey] = useState("");
  const [pairSortKey, setPairSortKey] = useState<GuidesPairSortKey>("user_count");
  const [pairSortDir, setPairSortDir] = useState<"asc" | "desc">("desc");

  const [languageFeaturePrimaryOnly, setLanguageFeaturePrimaryOnly] = useState(false);
  const [languageFeatureCategory, setLanguageFeatureCategory] = useState("");
  const [languageFeatureXSort, setLanguageFeatureXSort] = useState<LanguageFeatureXSort>("cefr");
  const [languageFeatureReadMetric, setLanguageFeatureReadMetric] =
    useState<LanguageFeatureReadMetric>("total_seconds");

  const cefrKey = useMemo(() => [...selectedCefr].sort().join(","), [selectedCefr]);
  const nativeKey = useMemo(() => [...selectedNative].sort().join(","), [selectedNative]);
  const learningKey = useMemo(() => [...selectedLearning].sort().join(","), [selectedLearning]);
  const modelKey = useMemo(() => [...selectedModels].sort().join(","), [selectedModels]);

  const overviewQuery = useQuery({
    queryKey: adminQueryKeys.grammarPairOverview(cefrKey, nativeKey, learningKey, modelKey),
    queryFn: () =>
      getGrammarPairOverview({
        cefr: selectedCefr,
        nativeLanguages: selectedNative,
        learningLanguages: selectedLearning,
        models: selectedModels,
      }),
  });

  const languageFeatureDimQuery = useQuery({
    queryKey: adminQueryKeys.languageFeatureLemmaDimensions(),
    queryFn: async () => getGrammarLemmaDimensions(),
  });

  const overviewRows = overviewQuery.data?.rows ?? [];
  const resolvedPairKey = useMemo(() => {
    if (overviewQuery.isPending || !overviewQuery.isSuccess) {
      return selectedPairKey;
    }
    if (overviewRows.length === 0) return "";
    const trimmed = selectedPairKey.trim();
    if (trimmed && overviewRows.some((row) => row.pair_key === trimmed)) {
      return trimmed;
    }
    return overviewRows[0].pair_key;
  }, [
    overviewQuery.isPending,
    overviewQuery.isSuccess,
    overviewRows,
    selectedPairKey,
  ]);

  const selectedPair = useMemo(
    () => overviewRows.find((row) => row.pair_key === resolvedPairKey) ?? null,
    [overviewRows, resolvedPairKey],
  );

  const languageFeatureGrammarQueriesEnabled =
    Boolean(resolvedPairKey) && (selectedPair?.lesson_count ?? 0) > 0;

  const languageFeatureCountsQuery = useQuery({
    queryKey: adminQueryKeys.languageFeatureLemmaCounts(
      resolvedPairKey,
      languageFeaturePrimaryOnly,
      cefrKey,
      languageFeatureCategory,
      modelKey,
    ),
    enabled: languageFeatureGrammarQueriesEnabled,
    queryFn: async () =>
      getGrammarFeatureLemmaCounts({
        language: resolvedPairKey,
        isPrimary: languageFeaturePrimaryOnly,
        cefr: selectedCefr.length ? selectedCefr : undefined,
        category: languageFeatureCategory.trim() || undefined,
        models: selectedModels,
      }),
  });

  const languageFeatureReadStatsQuery = useQuery({
    queryKey: adminQueryKeys.languageFeatureReadStats(
      resolvedPairKey,
      cefrKey,
      languageFeatureCategory,
      modelKey,
    ),
    enabled: languageFeatureGrammarQueriesEnabled,
    queryFn: async () =>
      getGrammarFeatureReadStats({
        language: resolvedPairKey,
        cefr: selectedCefr.length ? selectedCefr : undefined,
        category: languageFeatureCategory.trim() || undefined,
        models: selectedModels,
      }),
  });

  const sortedPairRows = useMemo(
    () => sortPairRows(overviewRows, pairSortKey, pairSortDir),
    [overviewRows, pairSortKey, pairSortDir],
  );

  const languageFeatureCefrLevels = overviewQuery.data?.cefr_levels ?? [];
  const nativeLanguages = overviewQuery.data?.native_languages ?? [];
  const learningLanguages = overviewQuery.data?.learning_languages ?? [];
  const catalogModels = overviewQuery.data?.models ?? [];
  const languageFeatureCategories = languageFeatureDimQuery.data?.categories ?? [];
  const languageFeatureRows = useMemo(
    () => languageFeatureCountsQuery.data?.rows ?? [],
    [languageFeatureCountsQuery.data],
  );

  const languageFeatureCountsLoading =
    overviewQuery.isPending ||
    (languageFeatureGrammarQueriesEnabled && languageFeatureCountsQuery.isPending);
  const languageFeatureCountsErr =
    languageFeatureGrammarQueriesEnabled && languageFeatureCountsQuery.isError
      ? errMessage(languageFeatureCountsQuery.error)
      : null;
  const languageFeatureReadStatsLoading =
    overviewQuery.isPending ||
    (languageFeatureGrammarQueriesEnabled && languageFeatureReadStatsQuery.isPending);
  const languageFeatureReadStatsErr =
    languageFeatureGrammarQueriesEnabled && languageFeatureReadStatsQuery.isError
      ? errMessage(languageFeatureReadStatsQuery.error)
      : null;

  const readStatsByCatalogId = useMemo(() => {
    const m = new Map<
      number,
      { total_read_seconds: number; reader_count: number; favorite_count: number }
    >();
    for (const r of languageFeatureReadStatsQuery.data?.rows ?? []) {
      m.set(Number(r.grammar_catalog_id), {
        total_read_seconds: r.total_read_seconds,
        reader_count: r.reader_count ?? 0,
        favorite_count: r.favorite_count ?? 0,
      });
    }
    return m;
  }, [languageFeatureReadStatsQuery.data?.rows]);

  const languageFeatureSortedChartContext = useMemo(
    () =>
      buildLanguageFeatureSortedChartContext(
        languageFeatureRows,
        languageFeatureXSort,
        [...chartLanguageFeatureGroupColors],
        chartTheme.barGreen,
      ),
    [languageFeatureRows, languageFeatureXSort],
  );

  const { languageFeatureBarData, languageFeatureBarOptions } = useMemo(() => {
    const config = buildLanguageFeatureBarConfig(
      languageFeatureSortedChartContext,
      chartForegroundColor,
    );
    return {
      languageFeatureBarData: config.data,
      languageFeatureBarOptions: config.options,
    };
  }, [languageFeatureSortedChartContext, chartForegroundColor]);

  const { languageFeatureReadBarData, languageFeatureReadBarOptions } = useMemo(() => {
    const config = buildLanguageFeatureReadBarConfig(
      languageFeatureSortedChartContext,
      readStatsByCatalogId,
      languageFeatureReadMetric,
      chartForegroundColor,
    );
    return {
      languageFeatureReadBarData: config.data,
      languageFeatureReadBarOptions: config.options,
    };
  }, [
    languageFeatureSortedChartContext,
    readStatsByCatalogId,
    languageFeatureReadMetric,
    chartForegroundColor,
  ]);

  const languageFeatureGrammarChartHeight = languageFeatureCountsLoading
    ? 380
    : Math.max(380, Math.min(2400, languageFeatureRows.length * 26 + 120));

  function togglePairSort(key: GuidesPairSortKey) {
    if (pairSortKey === key) {
      setPairSortDir((d) => (d === "asc" ? "desc" : "asc"));
      return;
    }
    setPairSortKey(key);
    setPairSortDir(key === "pair" ? "asc" : "desc");
  }

  return {
    selectedCefr,
    setSelectedCefr,
    selectedNative,
    setSelectedNative,
    selectedLearning,
    setSelectedLearning,
    selectedModels,
    setSelectedModels,
    resolvedPairKey,
    setSelectedPairKey,
    pairSortKey,
    pairSortDir,
    togglePairSort,
    languageFeaturePrimaryOnly,
    setLanguageFeaturePrimaryOnly,
    languageFeatureCategory,
    setLanguageFeatureCategory,
    languageFeatureXSort,
    setLanguageFeatureXSort,
    languageFeatureReadMetric,
    setLanguageFeatureReadMetric,
    overviewQuery,
    sortedPairRows,
    selectedPair,
    languageFeatureCefrLevels,
    nativeLanguages,
    learningLanguages,
    catalogModels,
    languageFeatureCategories,
    languageFeatureDimLoading: languageFeatureDimQuery.isPending,
    languageFeatureCountsQuery,
    languageFeatureReadStatsQuery,
    languageFeatureCountsLoading,
    languageFeatureCountsErr,
    languageFeatureReadStatsLoading,
    languageFeatureReadStatsErr,
    languageFeatureNoCatalogForPair: Boolean(selectedPair) && (selectedPair?.lesson_count ?? 0) === 0,
    languageFeatureGrammarChartHeight,
    languageFeatureBarData,
    languageFeatureBarOptions,
    languageFeatureReadBarData,
    languageFeatureReadBarOptions,
  };
}

export type GuidesAnalyticsState = ReturnType<typeof useGuidesAnalytics>;

export function sortPairRows(
  rows: GrammarPairOverviewRow[],
  key: GuidesPairSortKey,
  dir: "asc" | "desc",
): GrammarPairOverviewRow[] {
  const sign = dir === "asc" ? 1 : -1;
  return [...rows].sort((a, b) => {
    let cmp = 0;
    if (key === "pair") {
      cmp = pairLabel(a).localeCompare(pairLabel(b), undefined, { sensitivity: "base" });
    } else {
      cmp = a[key] - b[key];
    }
    if (cmp !== 0) return cmp * sign;
    // Same remaining keys as catalog/article/quiz pair ranking: users, then reads, then pair code.
    if (key !== "user_count") {
      cmp = b.user_count - a.user_count;
      if (cmp !== 0) return cmp;
    }
    if (key !== "read_count") {
      cmp = b.read_count - a.read_count;
      if (cmp !== 0) return cmp;
    }
    return a.pair_key.localeCompare(b.pair_key);
  });
}

export function pairLabel(row: GrammarPairOverviewRow): string {
  return `${row.native_language_name} → ${row.learning_language_name}`;
}
