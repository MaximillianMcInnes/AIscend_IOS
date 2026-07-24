import { ChartPanel, FunnelChart, UsersChart } from "@/components/chart-panel";
import { MetricGrid } from "@/components/metric-card";
import { PageHeader } from "@/components/page-header";
import { pageMeta, selectMetrics } from "@/lib/data";

export default function AcquisitionPage() {
  return (
    <div>
      <PageHeader {...pageMeta.acquisition} />
      <MetricGrid metrics={selectMetrics(["DAU", "WAU", "MAU", "New users"])} />
      <div className="mt-4 grid grid-cols-1 gap-4 xl:grid-cols-2">
        <ChartPanel title="Users over time">
          <UsersChart />
        </ChartPanel>
        <ChartPanel title="Signup to purchase funnel">
          <FunnelChart />
        </ChartPanel>
      </div>
    </div>
  );
}
