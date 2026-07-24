import { insightRows } from "@/lib/data";

export function InsightList() {
  return (
    <section className="panel rounded-lg p-4">
      <h2 className="mb-4 text-sm font-semibold text-platinum">Operating notes</h2>
      <div className="divide-y divide-platinum/10">
        {insightRows.map((row) => (
          <div key={row.label} className="py-3 first:pt-0 last:pb-0">
            <p className="text-xs uppercase tracking-[0.14em] text-muted">{row.label}</p>
            <div className="mt-1 flex items-center justify-between gap-4">
              <p className="text-sm font-medium text-platinum">{row.value}</p>
              <p className="text-right text-xs text-muted">{row.detail}</p>
            </div>
          </div>
        ))}
      </div>
    </section>
  );
}
