"use client";

import {
  Area,
  AreaChart,
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  ComposedChart,
  Line,
  LineChart,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis
} from "recharts";
import { endpoints, funnel, retention, timeline } from "@/lib/data";
import { compactNumber, money } from "@/lib/format";

type ChartPanelProps = {
  title: string;
  children: React.ReactNode;
};

export function ChartPanel({ title, children }: ChartPanelProps) {
  return (
    <section className="panel rounded-lg p-4">
      <h2 className="mb-4 text-sm font-semibold text-platinum">{title}</h2>
      <div className="h-72">{children}</div>
    </section>
  );
}

const tooltipStyle = {
  background: "#111318",
  border: "1px solid rgba(244,239,230,.12)",
  borderRadius: 8,
  color: "#f4efe6"
};

export function UsersChart() {
  return (
    <ResponsiveContainer width="100%" height="100%">
      <AreaChart data={timeline}>
        <defs>
          <linearGradient id="usersFill" x1="0" y1="0" x2="0" y2="1">
            <stop offset="5%" stopColor="#d9bb7f" stopOpacity={0.42} />
            <stop offset="95%" stopColor="#d9bb7f" stopOpacity={0.03} />
          </linearGradient>
        </defs>
        <CartesianGrid stroke="rgba(244,239,230,.07)" vertical={false} />
        <XAxis dataKey="date" stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} />
        <YAxis stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} tickFormatter={compactNumber} />
        <Tooltip contentStyle={tooltipStyle} />
        <Area type="monotone" dataKey="users" stroke="#d9bb7f" fill="url(#usersFill)" strokeWidth={2} />
      </AreaChart>
    </ResponsiveContainer>
  );
}

export function ScansChart() {
  return (
    <ResponsiveContainer width="100%" height="100%">
      <ComposedChart data={timeline}>
        <CartesianGrid stroke="rgba(244,239,230,.07)" vertical={false} />
        <XAxis dataKey="date" stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} />
        <YAxis stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} tickFormatter={compactNumber} />
        <Tooltip contentStyle={tooltipStyle} />
        <Bar dataKey="scans" fill="#8bd5ff" radius={[4, 4, 0, 0]} />
        <Line type="monotone" dataKey="errors" stroke="#ff6b6b" strokeWidth={2} dot={false} />
      </ComposedChart>
    </ResponsiveContainer>
  );
}

export function RevenueChart() {
  return (
    <ResponsiveContainer width="100%" height="100%">
      <AreaChart data={timeline}>
        <CartesianGrid stroke="rgba(244,239,230,.07)" vertical={false} />
        <XAxis dataKey="date" stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} />
        <YAxis stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} tickFormatter={money} />
        <Tooltip contentStyle={tooltipStyle} formatter={(value) => money(Number(value))} />
        <Area type="monotone" dataKey="revenue" stroke="#6fe7a7" fill="#6fe7a733" strokeWidth={2} />
      </AreaChart>
    </ResponsiveContainer>
  );
}

export function FunnelChart() {
  return (
    <ResponsiveContainer width="100%" height="100%">
      <BarChart data={funnel} layout="vertical" margin={{ left: 24 }}>
        <CartesianGrid stroke="rgba(244,239,230,.07)" horizontal={false} />
        <XAxis type="number" stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} tickFormatter={(v) => `${v}%`} />
        <YAxis type="category" dataKey="name" width={142} stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} />
        <Tooltip contentStyle={tooltipStyle} formatter={(value) => `${value}%`} />
        <Bar dataKey="conversion" radius={[0, 4, 4, 0]}>
          {funnel.map((_, index) => (
            <Cell key={index} fill={index === funnel.length - 1 ? "#d9bb7f" : "#8bd5ff"} />
          ))}
        </Bar>
      </BarChart>
    </ResponsiveContainer>
  );
}

export function RetentionCohorts() {
  return (
    <div className="overflow-hidden rounded-md border border-platinum/10">
      <table className="w-full min-w-[620px] border-collapse text-sm">
        <thead className="bg-platinum/[.045] text-left text-xs uppercase tracking-[0.14em] text-muted">
          <tr>
            <th className="px-4 py-3">Cohort</th>
            <th className="px-4 py-3">Users</th>
            <th className="px-4 py-3">D1</th>
            <th className="px-4 py-3">D7</th>
            <th className="px-4 py-3">D30</th>
          </tr>
        </thead>
        <tbody>
          {retention.map((row) => (
            <tr key={row.cohort} className="border-t border-platinum/10 text-platinum">
              <td className="px-4 py-3 text-muted">{row.cohort}</td>
              <td className="px-4 py-3">{compactNumber(row.users)}</td>
              <td className="px-4 py-3">{row.d1}%</td>
              <td className="px-4 py-3">{row.d7 || "-"}{row.d7 ? "%" : ""}</td>
              <td className="px-4 py-3">{row.d30 || "-"}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

export function EndpointLatencyChart() {
  return (
    <ResponsiveContainer width="100%" height="100%">
      <LineChart data={endpoints}>
        <CartesianGrid stroke="rgba(244,239,230,.07)" vertical={false} />
        <XAxis dataKey="endpoint" stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} />
        <YAxis stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} />
        <Tooltip contentStyle={tooltipStyle} />
        <Line type="monotone" dataKey="p50" stroke="#d9bb7f" strokeWidth={2} />
        <Line type="monotone" dataKey="p95" stroke="#ff6b6b" strokeWidth={2} />
      </LineChart>
    </ResponsiveContainer>
  );
}

export function AICostChart() {
  return (
    <ResponsiveContainer width="100%" height="100%">
      <AreaChart data={timeline}>
        <CartesianGrid stroke="rgba(244,239,230,.07)" vertical={false} />
        <XAxis dataKey="date" stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} />
        <YAxis stroke="#9a958b" fontSize={12} tickLine={false} axisLine={false} tickFormatter={money} />
        <Tooltip contentStyle={tooltipStyle} formatter={(value) => money(Number(value))} />
        <Area type="monotone" dataKey="aiCost" stroke="#8bd5ff" fill="#8bd5ff26" strokeWidth={2} />
      </AreaChart>
    </ResponsiveContainer>
  );
}
