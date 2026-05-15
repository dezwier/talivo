import { useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { adminQueryKeys } from "../../../lib/adminQueryKeys";
import {
  getExerciseDimensions,
  getExercisesByHour,
  getExercisesOverTime,
  getGrammarFeatureLemmaCounts,
  getGrammarFeatureReadStats,
  getGrammarLemmaDimensions,
} from "../../../lib/contracts/adminLearnAnalyticsContract";
import type { Breakdown } from "../../../lib/contracts/adminLearnAnalyticsContract";
import {
  cumulativeCounts,
  fillBuckets,
  formatISODate,
  LINE_CHART_DEFAULT_FROM,
} from "../../../lib/dateBuckets";
import {
  chartLanguageFeatureGroupColors,
  chartStackedPastel,
  chartTheme,
} from "../../../lib/chartTheme";
import { formatExerciseTypeLabel } from "../../../lib/exerciseTypeLabels";
import { normalizeStringList } from "../../../lib/normalizeApiLists";
import {
  buildExercisesBarData,
  buildExercisesBarOptions,
  buildLanguageFeatureBarConfig,
  buildLanguageFeatureReadBarConfig,
  buildLanguageFeatureSortedChartContext,
  dedupeGrammarLanguages,
  dedupeLanguages,
  errMessage,
  type LanguageFeatureReadMetric,
  type LanguageFeatureXSort,
} from "../learnTabHelpers";

export function useLearnAnalytics(chartForegroundColor: string) {
  const defaultTo = useMemo(() => formatISODate(new Date()), []);
  const [from, setFrom] = useState(LINE_CHART_DEFAULT_FROM);
  const [to, setTo] = useState(defaultTo);
  const [cumulative, setCumulative] = useState(true);

  const [breakdown, setBreakdown] = useState<Breakdown>("time_of_day");
  const [granularity, setGranularity] = useState<"hour" | "half_hour">("hour");

  const [selectedTypes, setSelectedTypes] = useState<string[]>([]);
  const [selectedLangs, setSelectedLangs] = useState<string[]>([]);

  const [languageFeatureLang, setLanguageFeatureLang] = useState("");
  const [languageFeaturePrimaryOnly, setLanguageFeaturePrimaryOnly] = useState(false);
  const [languageFeatureCefr, setLanguageFeatureCefr] = useState("");
  const [languageFeatureCategory, setLanguageFeatureCategory] = useState("");
  const [languageFeatureXSort, setLanguageFeatureXSort] = useState<LanguageFeatureXSort>("cefr");
  const [languageFeatureReadMetric, setLanguageFeatureReadMetric] =
    useState<LanguageFeatureReadMetric>("total_seconds");

  const typesKey = useMemo(() => [...selectedTypes].sort().join(","), [selectedTypes]);
  const langsKey = useMemo(() => [...selectedLangs].sort().join(","), [selectedLangs]);

  const dimQuery = useQuery({
    queryKey: adminQueryKeys.exerciseDimensions(),
    queryFn: async () => {
      const d = await getExerciseDimensions();
      const types = normalizeStringList(d.exercise_types);
      const sortedTypes = [...new Set(types)].sort((a, b) =>
        formatExerciseTypeLabel(a).localeCompare(formatExerciseTypeLabel(b), undefined, {
          sensitivity: "base",
        }),
      );
      const langRows = Array.isArray(d.languages) ? d.languages : [];
      const langs = dedupeLanguages(langRows);
      return { exerciseTypes: sortedTypes, languages: langs };
    },
  });

  const lineQuery = useQuery({
    queryKey: adminQueryKeys.exercisesOverTime(from, to, typesKey, langsKey),
    queryFn: async () => {
      const data = await getExercisesOverTime({
        from,
        to,
        exerciseTypes: selectedTypes,
        languages: selectedLangs,
      });
      return fillBuckets(from, to, data.buckets);
    },
  });

  const hourQuery = useQuery({
    queryKey: adminQueryKeys.exercisesByHour(
      from,
      to,
      breakdown,
      breakdown === "time_of_day" ? granularity : "",
      typesKey,
      langsKey,
    ),
    queryFn: async () =>
      getExercisesByHour({
        from,
        to,
        breakdown,
        granularity: breakdown === "time_of_day" ? granularity : undefined,
        exerciseTypes: selectedTypes,
        languages: selectedLangs,
      }),
  });

  const languageFeatureDimQuery = useQuery({
    queryKey: adminQueryKeys.languageFeatureLemmaDimensions(),
    queryFn: async () => getGrammarLemmaDimensions(),
  });

  const languageFeatureLanguages = useMemo(() => {
    const rows = languageFeatureDimQuery.data?.languages ?? [];
    return dedupeGrammarLanguages(
      rows.map((r) => ({
        language_code: r.language_code,
        language_name: r.language_name,
        tagged_lemma_count: r.tagged_lemma_count ?? 0,
      })),
    );
  }, [languageFeatureDimQuery.data?.languages]);

  const resolvedLanguageFeatureLang = useMemo(() => {
    if (languageFeatureDimQuery.isPending || !languageFeatureDimQuery.isSuccess) {
      return languageFeatureLang;
    }
    if (languageFeatureLanguages.length === 0) return "";
    const trimmed = languageFeatureLang.trim();
    if (trimmed && languageFeatureLanguages.some((l) => l.language_code === trimmed)) {
      return trimmed;
    }
    return languageFeatureLanguages[0].language_code;
  }, [
    languageFeatureDimQuery.isPending,
    languageFeatureDimQuery.isSuccess,
    languageFeatureLanguages,
    languageFeatureLang,
  ]);

  const languageFeatureLangSelectionValid = useMemo(() => {
    const trim = resolvedLanguageFeatureLang.trim();
    if (!trim) return false;
    return languageFeatureLanguages.some((l) => l.language_code === trim);
  }, [resolvedLanguageFeatureLang, languageFeatureLanguages]);

  const languageFeatureGrammarQueriesEnabled =
    languageFeatureDimQuery.isSuccess && languageFeatureLangSelectionValid;

  const languageFeatureCountsQuery = useQuery({
    queryKey: adminQueryKeys.languageFeatureLemmaCounts(
      resolvedLanguageFeatureLang,
      languageFeaturePrimaryOnly,
      languageFeatureCefr,
      languageFeatureCategory,
    ),
    enabled: languageFeatureGrammarQueriesEnabled,
    queryFn: async () => {
      const language = resolvedLanguageFeatureLang.trim();
      const cefrTrim = languageFeatureCefr.trim();
      const catTrim = languageFeatureCategory.trim();
      return getGrammarFeatureLemmaCounts({
        language,
        isPrimary: languageFeaturePrimaryOnly,
        cefr: cefrTrim || undefined,
        category: catTrim || undefined,
      });
    },
  });

  const languageFeatureReadStatsQuery = useQuery({
    queryKey: adminQueryKeys.languageFeatureReadStats(
      resolvedLanguageFeatureLang,
      languageFeatureCefr,
      languageFeatureCategory,
    ),
    enabled: languageFeatureGrammarQueriesEnabled,
    queryFn: async () => {
      const language = resolvedLanguageFeatureLang.trim();
      const cefrTrim = languageFeatureCefr.trim();
      const catTrim = languageFeatureCategory.trim();
      return getGrammarFeatureReadStats({
        language,
        cefr: cefrTrim || undefined,
        category: catTrim || undefined,
      });
    },
  });

  const exerciseTypes = dimQuery.data?.exerciseTypes ?? [];
  const languages = dimQuery.data?.languages ?? [];
  const dimLoading = dimQuery.isPending;

  const lineLoading = lineQuery.isPending;
  const lineErr = lineQuery.isError ? errMessage(lineQuery.error) : null;

  const hourData = hourQuery.data ?? null;
  const hourLoading = hourQuery.isPending;
  const hourErr = hourQuery.isError ? errMessage(hourQuery.error) : null;

  const languageFeatureCefrLevels = languageFeatureDimQuery.data?.cefr_levels ?? [];
  const languageFeatureCategories = languageFeatureDimQuery.data?.categories ?? [];
  const languageFeatureDimLoading = languageFeatureDimQuery.isPending;
  const languageFeatureRows = useMemo(
    () => languageFeatureCountsQuery.data?.rows ?? [],
    [languageFeatureCountsQuery.data],
  );
  const languageFeatureCountsLoading =
    languageFeatureDimLoading ||
    (languageFeatureDimQuery.isSuccess &&
      languageFeatureLanguages.length > 0 &&
      !languageFeatureLangSelectionValid) ||
    (languageFeatureGrammarQueriesEnabled && languageFeatureCountsQuery.isPending);
  const languageFeatureCountsErr =
    languageFeatureGrammarQueriesEnabled && languageFeatureCountsQuery.isError
      ? errMessage(languageFeatureCountsQuery.error)
      : null;

  const languageFeatureReadStatsLoading =
    languageFeatureDimLoading ||
    (languageFeatureDimQuery.isSuccess &&
      languageFeatureLanguages.length > 0 &&
      !languageFeatureLangSelectionValid) ||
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

  const lineData = useMemo(() => {
    const buckets = lineQuery.data ?? [];
    const labels = buckets.map((b) => b.date);
    const daily = buckets.map((b) => b.count);
    const data = cumulative ? cumulativeCounts(daily) : daily;
    return {
      labels,
      datasets: [
        {
          label: cumulative ? "Cumulative exercises" : "Exercises per day",
          data,
          borderColor: chartTheme.line.borderColor,
          backgroundColor: chartTheme.line.backgroundColor,
          tension: 0.15,
          fill: true,
        },
      ],
    };
  }, [lineQuery.data, cumulative]);

  const barData = useMemo(
    () => buildExercisesBarData(hourData, [...chartStackedPastel]),
    [hourData],
  );
  const barOptions = useMemo(() => buildExercisesBarOptions(hourData), [hourData]);

  const languageFeatureGrammarChartHeight = languageFeatureCountsLoading
    ? 380
    : Math.max(380, Math.min(2400, languageFeatureRows.length * 26 + 120));

  const languageFeatureNoCatalogLanguages =
    languageFeatureDimQuery.isSuccess && languageFeatureLanguages.length === 0;

  return {
    from,
    setFrom,
    to,
    setTo,
    cumulative,
    setCumulative,
    breakdown,
    setBreakdown,
    granularity,
    setGranularity,
    selectedTypes,
    setSelectedTypes,
    selectedLangs,
    setSelectedLangs,
    languageFeatureLang,
    setLanguageFeatureLang,
    languageFeaturePrimaryOnly,
    setLanguageFeaturePrimaryOnly,
    languageFeatureCefr,
    setLanguageFeatureCefr,
    languageFeatureCategory,
    setLanguageFeatureCategory,
    languageFeatureXSort,
    setLanguageFeatureXSort,
    languageFeatureReadMetric,
    setLanguageFeatureReadMetric,
    exerciseTypes,
    languages,
    dimLoading,
    lineQuery,
    lineLoading,
    lineErr,
    lineData,
    hourQuery,
    hourData,
    hourLoading,
    hourErr,
    barData,
    barOptions,
    languageFeatureLanguages,
    resolvedLanguageFeatureLang,
    languageFeatureDimLoading,
    languageFeatureCefrLevels,
    languageFeatureCategories,
    languageFeatureCountsQuery,
    languageFeatureReadStatsQuery,
    languageFeatureCountsLoading,
    languageFeatureCountsErr,
    languageFeatureReadStatsLoading,
    languageFeatureReadStatsErr,
    languageFeatureNoCatalogLanguages,
    languageFeatureGrammarChartHeight,
    languageFeatureBarData,
    languageFeatureBarOptions,
    languageFeatureReadBarData,
    languageFeatureReadBarOptions,
  };
}

export type LearnAnalyticsState = ReturnType<typeof useLearnAnalytics>;
