import { ChartPanel, RetentionCohorts, UsersChart } from "@/components/chart-panel";
import { MetricGrid } from "@/components/metric-card";
import { PageHeader } from "@/components/page-header";
import { pageMeta, selectMetrics } from "@/lib/data";

export default function RetentionPage() {
  return (
    <div>
      <PageHeader {...pageMeta.retention} />
      <MetricGrid metrics={selectMetrics(["DAU", "WAU", "MAU", "Premium conversion"])} />
      <div className="mt-4 grid grid-cols-1 gap-4 xl:grid-cols-2">
        <ChartPanel title="Users over time">
          <UsersChart />
        </ChartPanel>
        <section className="panel rounded-lg p-4">
          <h2 className="mb-4 text-sm font-semibold text-platinum">Retention cohorts</h2>
          <RetentionCohorts />
        </section>
      </div>
    </div>
  );
}
