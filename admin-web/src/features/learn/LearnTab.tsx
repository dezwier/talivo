import { useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Bar, Line } from "react-chartjs-2";
import { adminQueryKeys } from "../../lib/adminQueryKeys";
import {
  getExerciseDimensions,
  getExercisesByHour,
  getExercisesOverTime,
  getGrammarFeatureLemmaCounts,
  getGrammarFeatureReadStats,
  getGrammarLemmaDimensions,
} from "../../lib/contracts/adminLearnAnalyticsContract";
import type { Breakdown } from "../../lib/contracts/adminLearnAnalyticsContract";
import {
  cumulativeCounts,
  fillBuckets,
  formatISODate,
  LINE_CHART_DEFAULT_FROM,
} from "../../lib/dateBuckets";
import {
  chartLanguageFeatureGroupColors,
  chartStackedPastel,
  chartTheme,
} from "../../lib/chartTheme";
import { MultiSelectDropdown } from "../../components/MultiSelectDropdown";
import { formatExerciseTypeLabel } from "../../lib/exerciseTypeLabels";
import { normalizeStringList } from "../../lib/normalizeApiLists";
import { useResolvedCssVar } from "../../lib/theme";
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
} from "./learnTabHelpers";

export function LearnTab() {
  /** Chart.js canvas ignores inherited CSS; match panel text for legend and ticks. */
  const chartForegroundColor = useResolvedCssVar("--app-text", "#e8eaef");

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
  const [languageFeatureReadMetric, setLanguageFeatureReadMetric] = useState<LanguageFeatureReadMetric>(
    "total_seconds",
  );

  const typesKey = useMemo(
    () => [...selectedTypes].sort().join(","),
    [selectedTypes],
  );
  const langsKey = useMemo(
    () => [...selectedLangs].sort().join(","),
    [selectedLangs],
  );
  const dimQuery = useQuery({
    queryKey: adminQueryKeys.exerciseDimensions(),
    queryFn: async () => {
      const d = await getExerciseDimensions();
      const types = normalizeStringList(d.exercise_types);
      const sortedTypes = [...new Set(types)].sort((a, b) =>
        formatExerciseTypeLabel(a).localeCompare(
          formatExerciseTypeLabel(b),
          undefined,
          {
            sensitivity: "base",
          },
        ),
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
    queryFn: async () => {
      return getExercisesByHour({
        from,
        to,
        breakdown,
        granularity: breakdown === "time_of_day" ? granularity : undefined,
        exerciseTypes: selectedTypes,
        languages: selectedLangs,
      });
    },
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

  /** Effective language for queries and radios (auto-default when list loads or selection becomes invalid). */
  const resolvedLanguageFeatureLang = useMemo(() => {
    if (languageFeatureDimQuery.isPending || !languageFeatureDimQuery.isSuccess) {
      return languageFeatureLang;
    }
    if (languageFeatureLanguages.length === 0) {
      return "";
    }
    const trimmed = languageFeatureLang.trim();
    if (
      trimmed &&
      languageFeatureLanguages.some((l) => l.language_code === trimmed)
    ) {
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
    (languageFeatureGrammarQueriesEnabled &&
      languageFeatureCountsQuery.isPending);
  const languageFeatureCountsErr =
    languageFeatureGrammarQueriesEnabled && languageFeatureCountsQuery.isError
      ? errMessage(languageFeatureCountsQuery.error)
      : null;

  const languageFeatureReadStatsLoading =
    languageFeatureDimLoading ||
    (languageFeatureDimQuery.isSuccess &&
      languageFeatureLanguages.length > 0 &&
      !languageFeatureLangSelectionValid) ||
    (languageFeatureGrammarQueriesEnabled &&
      languageFeatureReadStatsQuery.isPending);
  const languageFeatureReadStatsErr =
    languageFeatureGrammarQueriesEnabled && languageFeatureReadStatsQuery.isError
      ? errMessage(languageFeatureReadStatsQuery.error)
      : null;

  const readStatsByCatalogId = useMemo(() => {
    const m = new Map<
      number,
      {
        total_read_seconds: number;
        reader_count: number;
        favorite_count: number;
      }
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

  const languageFeatureSortedChartContext = useMemo(() => {
    return buildLanguageFeatureSortedChartContext(
      languageFeatureRows,
      languageFeatureXSort,
      [...chartLanguageFeatureGroupColors],
      chartTheme.barGreen,
    );
  }, [languageFeatureRows, languageFeatureXSort]);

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

  const languageFeatureGrammarChartHeight =
    languageFeatureCountsLoading
      ? 380
      : Math.max(
          380,
          Math.min(2400, languageFeatureRows.length * 26 + 120),
        );

  const languageFeatureNoCatalogLanguages =
    languageFeatureDimQuery.isSuccess &&
    languageFeatureLanguages.length === 0;

  return (
    <div className="learn-tab-sections">
      <section className="learn-chapter learn-chapter--exercises">
        <div className="analytics learn-layout">
          <aside className="panel learn-filters-sidebar">
            <h2>Filters</h2>
            <div className="learn-filters-stack">
              <div className="learn-filter-field">
                <span>From</span>
                <input
                  type="date"
                  value={from}
                  onChange={(e) => setFrom(e.target.value)}
                />
              </div>
              <div className="learn-filter-field">
                <span>To</span>
                <input
                  type="date"
                  value={to}
                  onChange={(e) => setTo(e.target.value)}
                />
              </div>
              <MultiSelectDropdown
                title="Exercise types"
                loading={dimLoading}
                emptyText="No types"
                allSummary="All types"
                options={exerciseTypes.map((t) => ({
                  value: t,
                  label: formatExerciseTypeLabel(t),
                }))}
                selected={selectedTypes}
                onChange={setSelectedTypes}
              />
              <MultiSelectDropdown
                title="Target languages"
                loading={dimLoading}
                emptyText="No languages"
                allSummary="All languages"
                options={languages.map((lang) => ({
                  value: lang.language_code,
                  label: `${lang.language_name} (${lang.language_code})`,
                }))}
                selected={selectedLangs}
                onChange={setSelectedLangs}
              />
            </div>
          </aside>

          <div className="learn-charts-main">
            <section className="panel">
              <div className="chart-panel-header">
                <div className="chart-panel-header-text">
                  <h2>Exercises over time</h2>
                  <p className="muted">
                    Exercises completed per day (by end time), or a running
                    total.
                  </p>
                </div>
                <button
                  type="button"
                  className="btn"
                  onClick={() => void lineQuery.refetch()}
                >
                  Refresh
                </button>
              </div>
              <div className="chart-panel-controls">
                <label>
                  <input
                    type="checkbox"
                    checked={cumulative}
                    onChange={(e) => setCumulative(e.target.checked)}
                  />
                  Cumulative
                </label>
              </div>
              <div className="chart-wrap">
                {lineLoading ? (
                  <div className="chart-loading">
                    <p className="muted">Loading…</p>
                  </div>
                ) : lineErr ? (
                  <div className="chart-loading">
                    <p className="error">{lineErr}</p>
                  </div>
                ) : (
                  <Line
                    data={lineData}
                    options={{
                      responsive: true,
                      maintainAspectRatio: false,
                      plugins: {
                        legend: { display: false },
                      },
                      scales: {
                        x: { grid: { display: false } },
                        y: { beginAtZero: true, grid: { display: false } },
                      },
                    }}
                  />
                )}
              </div>
            </section>

            <section className="panel learn-hour-panel">
              <div className="chart-panel-header">
                <div className="chart-panel-header-text">
                  <h2>Exercises by local pattern</h2>
                  <p className="muted">
                    Buckets use each learner’s profile timezone (UTC if unset).
                    Choose time of day, weekday, calendar day, or day-of-year.
                  </p>
                </div>
                <button
                  type="button"
                  className="btn"
                  onClick={() => void hourQuery.refetch()}
                >
                  Refresh
                </button>
              </div>
              <div className="chart-panel-controls">
                <label className="learn-filter-select-label">
                  <span className="learn-filter-select-title">Breakdown</span>
                  <select
                    value={breakdown}
                    onChange={(e) => setBreakdown(e.target.value as Breakdown)}
                  >
                    <option value="time_of_day">Time of day</option>
                    <option value="weekday">Weekday</option>
                    <option value="day_of_month">Day of month</option>
                    <option value="day_of_year">Day of year</option>
                  </select>
                </label>
                {breakdown === "time_of_day" ? (
                  <label className="learn-filter-select-label">
                    <span className="learn-filter-select-title">
                      Granularity
                    </span>
                    <select
                      value={granularity}
                      onChange={(e) =>
                        setGranularity(e.target.value as "hour" | "half_hour")
                      }
                    >
                      <option value="hour">Hour</option>
                      <option value="half_hour">Half hour</option>
                    </select>
                  </label>
                ) : null}
              </div>

              <div className="chart-wrap chart-wrap-tall">
                {hourLoading ? (
                  <div className="chart-loading">
                    <p className="muted">Loading…</p>
                  </div>
                ) : hourErr ? (
                  <div className="chart-loading">
                    <p className="error">{hourErr}</p>
                  </div>
                ) : hourData ? (
                  <Bar data={barData} options={barOptions} />
                ) : null}
              </div>
            </section>
          </div>
        </div>
      </section>

      <section className="learn-chapter learn-chapter--grammar">
        <h2 className="learn-chapter-title">Language Features</h2>
        <div className="analytics learn-layout">
          <aside className="panel learn-filters-sidebar">
            <h2>Filters</h2>
            <div className="learn-filters-stack">
              <fieldset className="learn-filter-field learn-grammar-sort-fieldset learn-grammar-lang-fieldset">
                <legend className="learn-filter-select-title">
                  Learning language
                </legend>
                {languageFeatureDimLoading ? (
                  <p className="muted">Loading…</p>
                ) : languageFeatureLanguages.length === 0 ? (
                  <p className="muted">No learning languages in grammar catalog.</p>
                ) : (
                  <div className="learn-grammar-lang-radios">
                    {languageFeatureLanguages.map((lang) => (
                      <label
                        key={lang.language_code}
                        className="learn-grammar-primary-label"
                      >
                        <input
                          type="radio"
                          name="grammar-learning-lang"
                          checked={
                            resolvedLanguageFeatureLang === lang.language_code
                          }
                          onChange={() =>
                            setLanguageFeatureLang(lang.language_code)
                          }
                        />
                        {lang.language_name} ({lang.language_code})
                      </label>
                    ))}
                  </div>
                )}
              </fieldset>
              <label className="learn-filter-field learn-filter-select-label">
                <span className="learn-filter-select-title">CEFR</span>
                <select
                  value={languageFeatureCefr}
                  onChange={(e) => setLanguageFeatureCefr(e.target.value)}
                  disabled={languageFeatureDimLoading}
                >
                  <option value="">All</option>
                  {languageFeatureCefrLevels.map((c) => (
                    <option key={c} value={c}>
                      {c}
                    </option>
                  ))}
                </select>
              </label>
              <label className="learn-filter-field learn-filter-select-label">
                <span className="learn-filter-select-title">Category</span>
                <select
                  value={languageFeatureCategory}
                  onChange={(e) => setLanguageFeatureCategory(e.target.value)}
                  disabled={languageFeatureDimLoading}
                >
                  <option value="">All</option>
                  {languageFeatureCategories.map((cat) => (
                    <option key={cat} value={cat}>
                      {cat}
                    </option>
                  ))}
                </select>
              </label>
              <fieldset className="learn-filter-field learn-grammar-sort-fieldset">
                <legend className="learn-filter-select-title">Sort bars by</legend>
                <div className="learn-grammar-sort-radios">
                  <label className="learn-grammar-primary-label">
                    <input
                      type="radio"
                      name="grammar-x-sort"
                      checked={languageFeatureXSort === "cefr"}
                      onChange={() => setLanguageFeatureXSort("cefr")}
                    />
                    CEFR
                  </label>
                  <label className="learn-grammar-primary-label">
                    <input
                      type="radio"
                      name="grammar-x-sort"
                      checked={languageFeatureXSort === "category"}
                      onChange={() => setLanguageFeatureXSort("category")}
                    />
                    Category
                  </label>
                  <label className="learn-grammar-primary-label">
                    <input
                      type="radio"
                      name="grammar-x-sort"
                      checked={languageFeatureXSort === "count"}
                      onChange={() => setLanguageFeatureXSort("count")}
                    />
                    Count (high → low)
                  </label>
                </div>
              </fieldset>
            </div>
          </aside>

          <div className="learn-charts-main learn-grammar-charts-main">
            <div className="learn-grammar-charts-row">
              <section className="panel learn-grammar-chart-panel">
                <div className="chart-panel-header">
                  <div className="chart-panel-header-text">
                    <div className="chart-panel-header-title-row">
                      <h2>Lemmas per language feature</h2>
                      <button
                        type="button"
                        className="btn"
                        onClick={() => void languageFeatureCountsQuery.refetch()}
                      >
                        Refresh
                      </button>
                    </div>
                    <p className="muted">
                      Distinct tagged lemmas per catalog feature (learning
                      language, non-empty term).
                    </p>
                  </div>
                </div>
                <div className="chart-panel-controls">
                  <label className="learn-grammar-primary-label">
                    <input
                      type="checkbox"
                      checked={languageFeaturePrimaryOnly}
                      onChange={(e) =>
                        setLanguageFeaturePrimaryOnly(e.target.checked)
                      }
                    />
                    Primary tags only
                  </label>
                </div>
                <div
                  className="chart-wrap learn-grammar-bar-chart-wrap"
                  style={{ height: languageFeatureGrammarChartHeight }}
                >
                  {languageFeatureCountsLoading ? (
                    <div className="chart-loading">
                      <p className="muted">Loading…</p>
                    </div>
                  ) : languageFeatureNoCatalogLanguages ? (
                    <div className="chart-loading">
                      <p className="muted">
                        No grammar catalog languages to show.
                      </p>
                    </div>
                  ) : languageFeatureCountsErr ? (
                    <div className="chart-loading">
                      <p className="error">{languageFeatureCountsErr}</p>
                    </div>
                  ) : (
                    <Bar
                      data={languageFeatureBarData}
                      options={languageFeatureBarOptions}
                    />
                  )}
                </div>
              </section>
              <section className="panel learn-grammar-chart-panel">
                <div className="chart-panel-header">
                  <div className="chart-panel-header-text">
                    <div className="chart-panel-header-title-row">
                      <h2>Article reading</h2>
                      <button
                        type="button"
                        className="btn"
                        onClick={() =>
                          void languageFeatureReadStatsQuery.refetch()
                        }
                      >
                        Refresh
                      </button>
                    </div>
                    <p className="muted">
                      From user_grammar (all time): total reading time, readers, or how
                      many user×article rows are marked favorite (sum across locales).
                    </p>
                  </div>
                </div>
                <div className="chart-panel-controls">
                  <label className="learn-filter-field learn-filter-select-label">
                    <span className="learn-filter-select-title">
                      Reading chart
                    </span>
                    <select
                      value={languageFeatureReadMetric}
                      onChange={(e) => {
                        const v = e.target.value;
                        if (
                          v === "total_seconds" ||
                          v === "reader_count" ||
                          v === "favorite_count"
                        ) {
                          setLanguageFeatureReadMetric(v);
                        }
                      }}
                    >
                      <option value="total_seconds">Total reading time</option>
                      <option value="reader_count">
                        Number of users that read
                      </option>
                      <option value="favorite_count">
                        Times articles favorited
                      </option>
                    </select>
                  </label>
                </div>
                <div
                  className="chart-wrap learn-grammar-bar-chart-wrap"
                  style={{ height: languageFeatureGrammarChartHeight }}
                >
                  {languageFeatureCountsLoading ? (
                    <div className="chart-loading">
                      <p className="muted">Loading…</p>
                    </div>
                  ) : languageFeatureNoCatalogLanguages ? (
                    <div className="chart-loading">
                      <p className="muted">
                        No grammar catalog languages to show.
                      </p>
                    </div>
                  ) : languageFeatureCountsErr ? (
                    <div className="chart-loading">
                      <p className="error">{languageFeatureCountsErr}</p>
                    </div>
                  ) : languageFeatureReadStatsLoading ? (
                    <div className="chart-loading">
                      <p className="muted">Loading…</p>
                    </div>
                  ) : languageFeatureReadStatsErr ? (
                    <div className="chart-loading">
                      <p className="error">{languageFeatureReadStatsErr}</p>
                    </div>
                  ) : (
                    <Bar
                      data={languageFeatureReadBarData}
                      options={languageFeatureReadBarOptions}
                    />
                  )}
                </div>
              </section>
            </div>
          </div>
        </div>
      </section>
    </div>
  );
}
