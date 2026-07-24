import { AICostChart, ChartPanel, EndpointLatencyChart, FunnelChart, RevenueChart, ScansChart, UsersChart } from "@/components/chart-panel";
import { InsightList } from "@/components/insight-list";
import { MetricGrid } from "@/components/metric-card";
import { PageHeader } from "@/components/page-header";
import { metricCards, pageMeta } from "@/lib/data";

export default function OverviewPage() {
  return (
    <div>
      <PageHeader {...pageMeta.overview} />
      <MetricGrid metrics={metricCards} />
      <div className="mt-4 grid grid-cols-1 gap-4 xl:grid-cols-3">
        <div className="xl:col-span-2">
          <ChartPanel title="Users over time">
            <UsersChart />
          </ChartPanel>
        </div>
        <InsightList />
      </div>
      <div className="mt-4 grid grid-cols-1 gap-4 xl:grid-cols-2">
        <ChartPanel title="Scans over time">
          <ScansChart />
        </ChartPanel>
        <ChartPanel title="Revenue over time">
          <RevenueChart />
        </ChartPanel>
        <ChartPanel title="Funnel conversion">
          <FunnelChart />
        </ChartPanel>
        <ChartPanel title="Endpoint latency">
          <EndpointLatencyChart />
        </ChartPanel>
        <ChartPanel title="AI cost over time">
          <AICostChart />
        </ChartPanel>
      </div>
    </div>
  );
}
