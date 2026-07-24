"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { clsx } from "clsx";
import { Bell, Command, Search } from "lucide-react";
import { navItems } from "@/lib/data";

export function DashboardShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();

  return (
    <div className="min-h-screen bg-[radial-gradient(circle_at_30%_-10%,rgba(217,187,127,.16),transparent_32%),linear-gradient(180deg,#07080b,#090a0e_48%,#050609)]">
      <aside className="fixed inset-y-0 left-0 z-20 hidden w-64 border-r border-platinum/10 bg-obsidian/86 backdrop-blur-xl lg:block">
        <div className="flex h-16 items-center gap-3 border-b border-platinum/10 px-5">
          <div className="grid h-9 w-9 place-items-center rounded-md border border-champagne/35 bg-champagne/10">
            <Command className="h-4 w-4 text-champagne" />
          </div>
          <div>
            <p className="text-sm font-semibold tracking-wide text-platinum">AIScend</p>
            <p className="text-xs text-muted">Internal analytics</p>
          </div>
        </div>

        <nav className="space-y-1 px-3 py-4">
          {navItems.map((item) => {
            const active = pathname === item.href;
            const Icon = item.icon;
            return (
              <Link
                key={item.href}
                href={item.href}
                className={clsx(
                  "flex h-10 items-center gap-3 rounded-md px-3 text-sm transition",
                  active
                    ? "border border-champagne/25 bg-champagne/12 text-platinum"
                    : "text-muted hover:bg-platinum/5 hover:text-platinum"
                )}
              >
                <Icon className="h-4 w-4" />
                <span>{item.label}</span>
              </Link>
            );
          })}
        </nav>
      </aside>

      <div className="lg:pl-64">
        <header className="sticky top-0 z-10 border-b border-platinum/10 bg-obsidian/72 backdrop-blur-xl">
          <div className="flex h-16 items-center justify-between gap-4 px-4 sm:px-6 lg:px-8">
            <div className="flex min-w-0 flex-1 items-center gap-3 rounded-md border border-platinum/10 bg-platinum/[.035] px-3 py-2 text-muted">
              <Search className="h-4 w-4 shrink-0" />
              <span className="truncate text-sm">Search metrics, cohorts, endpoints</span>
            </div>
            <button className="grid h-9 w-9 place-items-center rounded-md border border-platinum/10 bg-platinum/[.035] text-muted transition hover:text-platinum" aria-label="Notifications">
              <Bell className="h-4 w-4" />
            </button>
          </div>
        </header>

        <main className="px-4 py-6 sm:px-6 lg:px-8">{children}</main>
      </div>
    </div>
  );
}
