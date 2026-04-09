import { useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Bar, Line } from "react-chartjs-2";
import { apiFetch } from "../../lib/api";
import { adminQueryKeys } from "../../lib/adminQueryKeys";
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

type LanguageFeatureLemmaDimensionsResponse = {
  languages: { language_code: string; language_name: string }[];
  cefr_levels: string[];
  categories: string[];
};

type LanguageFeatureRow = {
  grammar_catalog_id: number;
  feature_name: string;
  lemma_count: number;
  cefr: string;
  step: number | null;
  category_key: string;
};

type LanguageFeatureLemmaCountsResponse = {
  rows: LanguageFeatureRow[];
};

type DailyBucket = { date: string; count: number };
type ExercisesResponse = { buckets: DailyBucket[] };

type ExerciseDimensionsResponse = {
  exercise_types: string[];
  languages: { language_code: string; language_name: string }[];
};

type Breakdown = "time_of_day" | "weekday" | "day_of_month" | "day_of_year";

type ExercisesByHourResponse = {
  breakdown: Breakdown;
  granularity: "hour" | "half_hour" | null;
  slot_count: number;
  buckets: {
    slot: number;
    success_count: number;
    hint_count: number;
    fail_count: number;
  }[];
};

const WEEKDAY_LABELS = [
  "Mon",
  "Tue",
  "Wed",
  "Thu",
  "Fri",
  "Sat",
  "Sun",
] as const;

function slotLabel(slot: number, granularity: "hour" | "half_hour"): string {
  if (granularity === "hour") {
    return `${slot}:00`;
  }
  const h = Math.floor(slot / 2);
  const minute = (slot % 2) * 30;
  return `${h}:${minute === 0 ? "00" : "30"}`;
}

function bucketAxisLabel(
  breakdown: Breakdown,
  granularity: "hour" | "half_hour" | null,
  slot: number,
): string {
  if (breakdown === "time_of_day") {
    return slotLabel(slot, granularity ?? "hour");
  }
  if (breakdown === "weekday") {
    return WEEKDAY_LABELS[slot] ?? "";
  }
  if (breakdown === "day_of_month") {
    return String(slot + 1);
  }
  return String(slot + 1);
}

function dedupeLanguages(
  rows: { language_code: string; language_name: string }[],
): { language_code: string; language_name: string }[] {
  const seen = new Set<string>();
  const out: { language_code: string; language_name: string }[] = [];
  for (const r of rows) {
    if (seen.has(r.language_code)) continue;
    seen.add(r.language_code);
    out.push(r);
  }
  return out;
}

function errMessage(e: unknown): string {
  return e instanceof Error ? e.message : "Failed to load";
}

function compareLanguageFeatureStep(
  a: number | null | undefined,
  b: number | null | undefined,
): number {
  const sa = a ?? 1_000_000_000;
  const sb = b ?? 1_000_000_000;
  return sa - sb;
}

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

  const [languageFeatureLangs, setLanguageFeatureLangs] = useState<string[]>([]);
  const [languageFeaturePrimaryOnly, setLanguageFeaturePrimaryOnly] = useState(false);
  const [languageFeatureCefr, setLanguageFeatureCefr] = useState("");
  const [languageFeatureCategory, setLanguageFeatureCategory] = useState("");
  const [languageFeatureXSort, setLanguageFeatureXSort] = useState<
    "cefr" | "category" | "count"
  >("cefr");

  const typesKey = useMemo(
    () => [...selectedTypes].sort().join(","),
    [selectedTypes],
  );
  const langsKey = useMemo(
    () => [...selectedLangs].sort().join(","),
    [selectedLangs],
  );
  const languageFeatureLangsKey = useMemo(
    () => [...languageFeatureLangs].sort().join(","),
    [languageFeatureLangs],
  );

  const dimQuery = useQuery({
    queryKey: adminQueryKeys.exerciseDimensions(),
    queryFn: async () => {
      const d = await apiFetch<ExerciseDimensionsResponse>(
        "/api/v1/admin/analytics/exercise-dimensions",
      );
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
      const q = new URLSearchParams({ from, to });
      for (const t of selectedTypes) {
        q.append("exercise_type", t);
      }
      for (const l of selectedLangs) {
        q.append("language", l);
      }
      const data = await apiFetch<ExercisesResponse>(
        `/api/v1/admin/analytics/exercises-over-time?${q.toString()}`,
      );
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
      const q = new URLSearchParams({ from, to, breakdown });
      if (breakdown === "time_of_day") {
        q.set("granularity", granularity);
      }
      for (const t of selectedTypes) {
        q.append("exercise_type", t);
      }
      for (const l of selectedLangs) {
        q.append("language", l);
      }
      return apiFetch<ExercisesByHourResponse>(
        `/api/v1/admin/analytics/exercises-by-hour?${q.toString()}`,
      );
    },
  });

  const languageFeatureDimQuery = useQuery({
    queryKey: adminQueryKeys.languageFeatureLemmaDimensions(),
    queryFn: async () =>
      apiFetch<LanguageFeatureLemmaDimensionsResponse>(
        "/api/v1/admin/analytics/grammar-lemma-dimensions",
      ),
  });

  const languageFeatureCountsQuery = useQuery({
    queryKey: adminQueryKeys.languageFeatureLemmaCounts(
      languageFeatureLangsKey,
      languageFeaturePrimaryOnly,
      languageFeatureCefr,
      languageFeatureCategory,
    ),
    queryFn: async () => {
      const q = new URLSearchParams();
      for (const code of languageFeatureLangs) {
        q.append("language", code);
      }
      if (languageFeaturePrimaryOnly) {
        q.set("is_primary", "true");
      }
      const cefrTrim = languageFeatureCefr.trim();
      if (cefrTrim) {
        q.set("cefr", cefrTrim);
      }
      const catTrim = languageFeatureCategory.trim();
      if (catTrim) {
        q.set("category", catTrim);
      }
      const qs = q.toString();
      const url = qs
        ? `/api/v1/admin/analytics/grammar-feature-lemma-counts?${qs}`
        : "/api/v1/admin/analytics/grammar-feature-lemma-counts";
      return apiFetch<LanguageFeatureLemmaCountsResponse>(url);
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

  const languageFeatureLanguages = useMemo(() => {
    const rows = languageFeatureDimQuery.data?.languages ?? [];
    return dedupeLanguages(rows);
  }, [languageFeatureDimQuery.data?.languages]);
  const languageFeatureCefrLevels = languageFeatureDimQuery.data?.cefr_levels ?? [];
  const languageFeatureCategories = languageFeatureDimQuery.data?.categories ?? [];
  const languageFeatureDimLoading = languageFeatureDimQuery.isPending;
  const languageFeatureRows = languageFeatureCountsQuery.data?.rows ?? [];
  const languageFeatureCountsLoading = languageFeatureCountsQuery.isPending;
  const languageFeatureCountsErr = languageFeatureCountsQuery.isError
    ? errMessage(languageFeatureCountsQuery.error)
    : null;

  const { languageFeatureBarData, languageFeatureBarOptions } = useMemo(() => {
    const rows = languageFeatureRows.map((r) => ({
      ...r,
      step: r.step ?? null,
      cefr: r.cefr ?? "",
      category_key: r.category_key ?? "",
    }));
    if (languageFeatureXSort === "count") {
      rows.sort((a, b) => {
        if (b.lemma_count !== a.lemma_count) {
          return b.lemma_count - a.lemma_count;
        }
        return a.feature_name.localeCompare(b.feature_name);
      });
    } else if (languageFeatureXSort === "cefr") {
      rows.sort((a, b) => {
        const c = a.cefr.localeCompare(b.cefr, undefined, {
          sensitivity: "base",
        });
        if (c !== 0) return c;
        const s = compareLanguageFeatureStep(a.step, b.step);
        if (s !== 0) return s;
        return a.feature_name.localeCompare(b.feature_name);
      });
    } else {
      rows.sort((a, b) => {
        const c = a.category_key.localeCompare(b.category_key, undefined, {
          sensitivity: "base",
        });
        if (c !== 0) return c;
        const s = compareLanguageFeatureStep(a.step, b.step);
        if (s !== 0) return s;
        return a.feature_name.localeCompare(b.feature_name);
      });
    }

    const groupLabel = (r: (typeof rows)[0]) =>
      languageFeatureXSort === "cefr"
        ? r.cefr.trim() || "—"
        : languageFeatureXSort === "category"
          ? r.category_key.trim() || "—"
          : "";

    const uniqueGroups =
      languageFeatureXSort === "count"
        ? []
        : [
            ...new Set(rows.map((r) => groupLabel(r))),
          ].sort((a, b) =>
            a.localeCompare(b, undefined, { sensitivity: "base" }),
          );

    const colorByGroup = new Map<string, string>();
    uniqueGroups.forEach((g, i) => {
      colorByGroup.set(
        g,
        chartLanguageFeatureGroupColors[
          i % chartLanguageFeatureGroupColors.length
        ],
      );
    });

    const backgroundColor =
      languageFeatureXSort === "count"
        ? rows.map(() => chartTheme.barGreen)
        : rows.map((r) => colorByGroup.get(groupLabel(r))!);

    const data = {
      labels: rows.map((r) =>
        r.step != null ? `${r.step}. ${r.feature_name}` : `—. ${r.feature_name}`,
      ),
      datasets: [
        {
          label: "Lemmas",
          data: rows.map((r) => r.lemma_count),
          backgroundColor,
        },
      ],
    };

    const options = {
      responsive: true as const,
      maintainAspectRatio: false as const,
      /** Default text color; custom legend items still need `fontColor` each. */
      color: chartForegroundColor,
      /** Features on Y, lemma counts on X (horizontal bars). */
      indexAxis: "y" as const,
      plugins: {
        legend: {
          display: uniqueGroups.length > 0,
          position: "top" as const,
          labels: {
            color: chartForegroundColor,
            generateLabels: () =>
              uniqueGroups.map((g) => ({
                text: g,
                fillStyle: colorByGroup.get(g),
                strokeStyle: colorByGroup.get(g),
                fontColor: chartForegroundColor,
                lineWidth: 0,
                hidden: false,
                datasetIndex: 0,
              })),
          },
        },
      },
      scales: {
        x: {
          beginAtZero: true,
          grid: { display: false },
          ticks: { color: chartForegroundColor },
        },
        y: {
          grid: { display: false },
          ticks: {
            color: chartForegroundColor,
            autoSkip: false,
            /** Left y-axis: 'far' = left-align label text (default 'near' is right-aligned). */
            crossAlign: "far" as const,
          },
        },
      },
    };

    return {
      languageFeatureBarData: data,
      languageFeatureBarOptions: options,
    };
  }, [languageFeatureRows, languageFeatureXSort, chartForegroundColor]);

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

  const barData = useMemo(() => {
    if (!hourData) {
      return {
        labels: [] as string[],
        datasets: [] as {
          label: string;
          data: number[];
          backgroundColor: string;
        }[],
      };
    }
    const { buckets: b } = hourData;
    const labels = b.map((_, i) => `t${i}`);
    return {
      labels,
      datasets: [
        {
          label: "Success",
          data: b.map((row) => row.success_count),
          backgroundColor: chartStackedPastel[0],
        },
        {
          label: "Hint",
          data: b.map((row) => row.hint_count),
          backgroundColor: chartStackedPastel[1],
        },
        {
          label: "Fail",
          data: b.map((row) => row.fail_count),
          backgroundColor: chartStackedPastel[2],
        },
      ],
    };
  }, [hourData]);

  const barOptions = useMemo(() => {
    if (!hourData) {
      return {
        responsive: true as const,
        maintainAspectRatio: false as const,
        plugins: { legend: { position: "top" as const } },
        scales: {
          x: {
            stacked: true as const,
            grid: { display: false },
            ticks: {
              maxRotation: 45,
              minRotation: 0,
              autoSkip: true,
              maxTicksLimit: undefined as number | undefined,
            },
          },
          y: {
            stacked: true as const,
            beginAtZero: true,
            grid: { display: false },
          },
        },
      };
    }
    const b = hourData.buckets;
    const bd = hourData.breakdown;
    const g = hourData.granularity;
    const maxTicks =
      bd === "time_of_day"
        ? g === "half_hour"
          ? 24
          : undefined
        : bd === "day_of_year"
          ? 18
          : bd === "day_of_month"
            ? 16
            : undefined;
    const tickRotation = bd === "day_of_year" ? 65 : 45;
    return {
      responsive: true as const,
      maintainAspectRatio: false as const,
      plugins: { legend: { position: "top" as const } },
      scales: {
        x: {
          stacked: true as const,
          grid: { display: false },
          ticks: {
            maxRotation: tickRotation,
            minRotation: 0,
            autoSkip: true,
            maxTicksLimit: maxTicks,
            callback: (_tickVal: string | number, index: number) => {
              const row = b[index];
              return row ? bucketAxisLabel(bd, g, row.slot) : "";
            },
          },
        },
        y: {
          stacked: true as const,
          beginAtZero: true,
          grid: { display: false },
        },
      },
    };
  }, [hourData]);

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
              <MultiSelectDropdown
                title="Learning languages"
                loading={languageFeatureDimLoading}
                emptyText="No languages"
                allSummary="All languages"
                options={languageFeatureLanguages.map((lang) => ({
                  value: lang.language_code,
                  label: `${lang.language_name} (${lang.language_code})`,
                }))}
                selected={languageFeatureLangs}
                onChange={setLanguageFeatureLangs}
              />
              <div className="learn-filter-field">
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
            <section className="panel learn-grammar-chart-panel">
              <div className="chart-panel-header">
                <div className="chart-panel-header-text">
                  <h2>Lemmas per language feature</h2>
                  <p className="muted">
                    Distinct tagged lemmas per catalog feature (learning
                    language, non-empty term).
                  </p>
                </div>
                <button
                  type="button"
                  className="btn"
                  onClick={() => void languageFeatureCountsQuery.refetch()}
                >
                  Refresh
                </button>
              </div>
              <div
                className="chart-wrap learn-grammar-bar-chart-wrap"
                style={{
                  height: languageFeatureCountsLoading
                    ? 380
                    : Math.max(
                        380,
                        Math.min(2400, languageFeatureRows.length * 26 + 120),
                      ),
                }}
              >
                {languageFeatureCountsLoading ? (
                  <div className="chart-loading">
                    <p className="muted">Loading…</p>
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
          </div>
        </div>
      </section>
    </div>
  );
}
