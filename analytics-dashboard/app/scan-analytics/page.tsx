import { ChartPanel, EndpointLatencyChart, ScansChart } from "@/components/chart-panel";
import { MetricGrid } from "@/components/metric-card";
import { PageHeader } from "@/components/page-header";
import { pageMeta, selectMetrics } from "@/lib/data";

export default function ScanAnalyticsPage() {
  return (
    <div>
      <PageHeader {...pageMeta.scan} />
      <MetricGrid metrics={selectMetrics(["Scans today", "Average scan time", "Scan failure rate", "Cost per scan"])} />
      <div className="mt-4 grid grid-cols-1 gap-4 xl:grid-cols-2">
        <ChartPanel title="Scans over time">
          <ScansChart />
        </ChartPanel>
        <ChartPanel title="Scan endpoint latency">
          <EndpointLatencyChart />
        </ChartPanel>
      </div>
    </div>
  );
}
