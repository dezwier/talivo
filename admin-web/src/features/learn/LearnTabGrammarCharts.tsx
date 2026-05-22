import { Bar } from "react-chartjs-2";
import { FilterSidebar } from "../../components/FilterSidebar";
import type { LearnAnalyticsState } from "./hooks/useLearnAnalytics";

export function LearnTabGrammarCharts(a: LearnAnalyticsState) {
  const {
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
  } = a;

  return (
      <section className="learn-chapter learn-chapter--grammar">
        <h2 className="learn-chapter-title">Language Features</h2>
        <div className="analytics learn-layout">
          <FilterSidebar>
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
          </FilterSidebar>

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
  );
}
