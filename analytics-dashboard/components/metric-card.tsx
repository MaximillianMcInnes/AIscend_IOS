import { clsx } from "clsx";
import type { Metric } from "@/lib/data";

const toneClass: Record<Metric["tone"], string> = {
  good: "text-success",
  neutral: "text-cyanline",
  warn: "text-champagne",
  bad: "text-danger"
};

export function MetricCard({ metric }: { metric: Metric }) {
  return (
    <div className="panel rounded-lg p-4">
      <p className="truncate text-xs font-medium uppercase tracking-[0.14em] text-muted">{metric.label}</p>
      <div className="mt-3 flex items-end justify-between gap-3">
        <p className="text-2xl font-semibold tracking-normal text-platinum">{metric.value}</p>
        <p className={clsx("text-sm font-medium", toneClass[metric.tone])}>{metric.delta}</p>
      </div>
    </div>
  );
}

export function MetricGrid({ metrics }: { metrics: Metric[] }) {
  return (
    <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 xl:grid-cols-4">
      {metrics.map((metric) => (
        <MetricCard key={metric.label} metric={metric} />
      ))}
    </div>
  );
}
