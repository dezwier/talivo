import { useResolvedCssVar } from "../../lib/theme";
import { useLearnAnalytics } from "./hooks/useLearnAnalytics";
import { LearnTabExerciseCharts } from "./LearnTabExerciseCharts";
import { LearnTabGrammarCharts } from "./LearnTabGrammarCharts";

export function LearnTab() {
  const chartForegroundColor = useResolvedCssVar("--app-text", "#e8eaef");
  const analytics = useLearnAnalytics(chartForegroundColor);

  return (
    <div className="learn-tab-sections">
      <LearnTabExerciseCharts {...analytics} />
      <LearnTabGrammarCharts {...analytics} />
    </div>
  );
}
