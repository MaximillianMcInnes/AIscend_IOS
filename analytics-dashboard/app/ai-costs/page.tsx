import { AICostChart, ChartPanel, ScansChart } from "@/components/chart-panel";
import { MetricGrid } from "@/components/metric-card";
import { PageHeader } from "@/components/page-header";
import { highestCostUsers, pageMeta, selectMetrics } from "@/lib/data";

export default function AICostsPage() {
  return (
    <div>
      <PageHeader {...pageMeta.aiCosts} />
      <MetricGrid
        metrics={selectMetrics([
          "Total AI cost today",
          "Cost per user",
          "Cost per scan",
          "Cost per best version",
          "Failed AI requests"
        ])}
      />
      <div className="mt-4 grid grid-cols-1 gap-4 xl:grid-cols-2">
        <ChartPanel title="AI cost over time">
          <AICostChart />
        </ChartPanel>
        <section className="panel rounded-lg p-4">
          <h2 className="mb-4 text-sm font-semibold text-platinum">Highest cost users</h2>
          <div className="overflow-hidden rounded-md border border-platinum/10">
            <table className="w-full min-w-[520px] border-collapse text-sm">
              <thead className="bg-platinum/[.045] text-left text-xs uppercase tracking-[0.14em] text-muted">
                <tr>
                  <th className="px-4 py-3">User</th>
                  <th className="px-4 py-3">Cost</th>
                  <th className="px-4 py-3">Requests</th>
                  <th className="px-4 py-3">Failed</th>
                </tr>
              </thead>
              <tbody>
                {highestCostUsers.map((user) => (
                  <tr key={user.userId} className="border-t border-platinum/10 text-platinum">
                    <td className="px-4 py-3 font-medium">{user.userId}</td>
                    <td className="px-4 py-3 text-cyanline">${user.totalCost.toFixed(2)}</td>
                    <td className="px-4 py-3">{user.requests}</td>
                    <td className="px-4 py-3 text-muted">{user.failedRequests}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>
        <ChartPanel title="Scans over time">
          <ScansChart />
        </ChartPanel>
      </div>
    </div>
  );
}
