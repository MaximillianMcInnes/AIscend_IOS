import { ChartPanel, EndpointLatencyChart, ScansChart } from "@/components/chart-panel";
import { MetricGrid } from "@/components/metric-card";
import { PageHeader } from "@/components/page-header";
import { pageMeta, selectMetrics } from "@/lib/data";

export default function ErrorsPage() {
  return (
    <div>
      <PageHeader {...pageMeta.errors} />
      <MetricGrid metrics={selectMetrics(["Backend error rate", "Scan failure rate", "Average scan time", "Failed AI requests"])} />
      <div className="mt-4 grid grid-cols-1 gap-4 xl:grid-cols-2">
        <ChartPanel title="Endpoint latency">
          <EndpointLatencyChart />
        </ChartPanel>
        <ChartPanel title="Scan failures and volume">
          <ScansChart />
        </ChartPanel>
      </div>
    </div>
  );
}
