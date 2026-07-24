import type { LucideIcon } from "lucide-react";

type PageHeaderProps = {
  eyebrow: string;
  title: string;
  subtitle: string;
  icon: LucideIcon;
};

export function PageHeader({ eyebrow, title, subtitle, icon: Icon }: PageHeaderProps) {
  return (
    <div className="mb-6 flex flex-col gap-4 border-b border-platinum/10 pb-5 md:flex-row md:items-end md:justify-between">
      <div className="max-w-3xl">
        <div className="mb-2 flex items-center gap-2 text-xs font-medium uppercase tracking-[0.18em] text-champagne">
          <Icon className="h-4 w-4" />
          <span>{eyebrow}</span>
        </div>
        <h1 className="text-2xl font-semibold tracking-normal text-platinum sm:text-3xl">{title}</h1>
        <p className="mt-2 max-w-2xl text-sm leading-6 text-muted">{subtitle}</p>
      </div>
      <div className="flex items-center gap-2 text-xs text-muted">
        <span className="h-2 w-2 rounded-full bg-success" />
        <span>Live sample data</span>
      </div>
    </div>
  );
}
