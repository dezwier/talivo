import type { GrammarPairOverviewRow } from "../../lib/contracts/adminLearnAnalyticsContract";
import type { GuidesAnalyticsState, GuidesPairSortKey } from "./hooks/useGuidesAnalytics";
import { pairLabel } from "./hooks/useGuidesAnalytics";

const SORT_COLUMNS: { key: GuidesPairSortKey; label: string; className: string }[] = [
  { key: "pair", label: "Language pair", className: "col-pair" },
  { key: "user_count", label: "Users", className: "col-num" },
  { key: "read_count", label: "Reads", className: "col-num" },
  { key: "lesson_count", label: "Lessons", className: "col-num" },
  { key: "article_count", label: "Articles", className: "col-num" },
  { key: "quiz_article_count", label: "Articles covered", className: "col-num" },
  { key: "quiz_question_count", label: "Quiz questions", className: "col-num" },
];

export function GuidesPairTable(a: GuidesAnalyticsState) {
  const {
    overviewQuery,
    sortedPairRows,
    resolvedPairKey,
    setSelectedPairKey,
    pairSortKey,
    togglePairSort,
    pairSortDir,
  } = a;

  const err = overviewQuery.isError
    ? overviewQuery.error instanceof Error
      ? overviewQuery.error.message
      : "Failed to load"
    : null;

  return (
    <section className="panel">
      <div className="chart-panel-header">
        <div className="chart-panel-header-text">
          <div className="chart-panel-header-title-row">
            <h2>Language pairs</h2>
            <button type="button" className="btn" onClick={() => void overviewQuery.refetch()}>
              Refresh
            </button>
          </div>
          <p className="muted">
            Users per native–learning pair, plus finished article reads, catalog lessons,
            articles, articles with a quiz, and total quiz questions. Default order matches
            generation: most users, then most reads. Ties on other columns use the same
            fallback. Select a row to load language features below. Lesson, article, and
            quiz counts follow the CEFR filter; user and read counts do not.
          </p>
        </div>
      </div>
      {err && <p className="error">{err}</p>}
      {overviewQuery.isPending ? (
        <p className="muted">Loading…</p>
      ) : (
        <>
          <p className="muted">
            {sortedPairRows.length} pair{sortedPairRows.length === 1 ? "" : "s"}
          </p>
          <div className="table-wrap">
            <table className="data-table guides-pair-table">
              <thead>
                <tr>
                  {SORT_COLUMNS.map((col) => (
                    <th key={col.key} className={col.className}>
                      <button
                        type="button"
                        className="th-sort-btn"
                        onClick={() => togglePairSort(col.key)}
                      >
                        {col.label}
                        {pairSortKey === col.key ? (pairSortDir === "asc" ? " ▲" : " ▼") : ""}
                      </button>
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {sortedPairRows.length === 0 ? (
                  <tr>
                    <td colSpan={SORT_COLUMNS.length}>
                      <span className="muted">No language pairs match these filters.</span>
                    </td>
                  </tr>
                ) : (
                  sortedPairRows.map((row) => (
                    <PairRow
                      key={row.pair_key}
                      row={row}
                      selected={row.pair_key === resolvedPairKey}
                      onSelect={() => setSelectedPairKey(row.pair_key)}
                    />
                  ))
                )}
              </tbody>
            </table>
          </div>
        </>
      )}
    </section>
  );
}

function PairRow({
  row,
  selected,
  onSelect,
}: {
  row: GrammarPairOverviewRow;
  selected: boolean;
  onSelect: () => void;
}) {
  return (
    <tr
      className={selected ? "is-selected" : undefined}
      onClick={onSelect}
      onKeyDown={(e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          onSelect();
        }
      }}
      tabIndex={0}
      aria-selected={selected}
    >
      <td className="col-pair">
        <span className="guides-pair-name">{pairLabel(row)}</span>
        <span className="muted guides-pair-stem"> {row.pair_key}</span>
      </td>
      <td className="col-num">{row.user_count.toLocaleString()}</td>
      <td className="col-num">{row.read_count.toLocaleString()}</td>
      <td className="col-num">{row.lesson_count.toLocaleString()}</td>
      <td className="col-num">{row.article_count.toLocaleString()}</td>
      <td className="col-num">{row.quiz_article_count.toLocaleString()}</td>
      <td className="col-num">{row.quiz_question_count.toLocaleString()}</td>
    </tr>
  );
}
