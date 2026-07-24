import { ChartPanel, FunnelChart, RevenueChart } from "@/components/chart-panel";
import { MetricGrid } from "@/components/metric-card";
import { PageHeader } from "@/components/page-header";
import { pageMeta, selectMetrics } from "@/lib/data";

export default function RevenuePage() {
  return (
    <div>
      <PageHeader {...pageMeta.revenue} />
      <MetricGrid metrics={selectMetrics(["Premium conversion", "MRR", "New users", "WAU"])} />
      <div className="mt-4 grid grid-cols-1 gap-4 xl:grid-cols-2">
        <ChartPanel title="Revenue over time">
          <RevenueChart />
        </ChartPanel>
        <ChartPanel title="Subscription funnel conversion">
          <FunnelChart />
        </ChartPanel>
      </div>
    </div>
  );
}
