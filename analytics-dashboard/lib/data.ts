import {
  Activity,
  AlertTriangle,
  BarChart3,
  Bot,
  Clock,
  CreditCard,
  LineChart,
  ScanFace,
  ShieldCheck,
  Sparkles,
  TrendingUp,
  Users
} from "lucide-react";

export type Metric = {
  label: string;
  value: string;
  delta: string;
  tone: "good" | "neutral" | "warn" | "bad";
};

export type SeriesPoint = {
  date: string;
  users: number;
  scans: number;
  revenue: number;
  aiCost: number;
  errors: number;
};

export type FunnelStep = {
  name: string;
  users: number;
  conversion: number;
};

export type RetentionRow = {
  cohort: string;
  users: number;
  d1: number;
  d7: number;
  d30: number;
};

export type EndpointMetric = {
  endpoint: string;
  p50: number;
  p95: number;
  errorRate: number;
};

export type HighCostUser = {
  userId: string;
  totalCost: number;
  requests: number;
  failedRequests: number;
};

export const navItems = [
  { href: "/", label: "Overview", icon: BarChart3 },
  { href: "/acquisition", label: "Acquisition", icon: Users },
  { href: "/scan-analytics", label: "Scan Analytics", icon: ScanFace },
  { href: "/revenue", label: "Revenue", icon: CreditCard },
  { href: "/retention", label: "Retention", icon: Activity },
  { href: "/ai-costs", label: "AI Costs", icon: Bot },
  { href: "/errors", label: "Errors", icon: AlertTriangle }
];

export const metricCards: Metric[] = [
  { label: "DAU", value: "14,820", delta: "+8.4%", tone: "good" },
  { label: "WAU", value: "72,410", delta: "+12.1%", tone: "good" },
  { label: "MAU", value: "238,900", delta: "+18.6%", tone: "good" },
  { label: "New users", value: "3,284", delta: "+6.2%", tone: "good" },
  { label: "Scans today", value: "9,642", delta: "+4.9%", tone: "good" },
  { label: "Average scan time", value: "18.7s", delta: "-1.8s", tone: "good" },
  { label: "Scan failure rate", value: "2.8%", delta: "-0.4%", tone: "good" },
  { label: "Premium conversion", value: "7.6%", delta: "+0.9%", tone: "good" },
  { label: "MRR", value: "$184.2k", delta: "+13.7%", tone: "good" },
  { label: "Total AI cost today", value: "$412", delta: "+3.1%", tone: "neutral" },
  { label: "Cost per user", value: "$0.028", delta: "-2.4%", tone: "good" },
  { label: "Cost per scan", value: "$0.043", delta: "-7.5%", tone: "good" },
  { label: "Cost per best version", value: "$0.19", delta: "-5.2%", tone: "good" },
  { label: "Failed AI requests", value: "51", delta: "+4", tone: "warn" },
  { label: "Backend error rate", value: "0.42%", delta: "+0.06%", tone: "warn" }
];

export const timeline: SeriesPoint[] = [
  { date: "Jun 1", users: 9100, scans: 4800, revenue: 4200, aiCost: 220, errors: 32 },
  { date: "Jun 2", users: 9800, scans: 5200, revenue: 4600, aiCost: 238, errors: 29 },
  { date: "Jun 3", users: 10300, scans: 5900, revenue: 5100, aiCost: 256, errors: 33 },
  { date: "Jun 4", users: 11100, scans: 6100, revenue: 5800, aiCost: 281, errors: 38 },
  { date: "Jun 5", users: 11600, scans: 6500, revenue: 6400, aiCost: 304, errors: 36 },
  { date: "Jun 6", users: 12500, scans: 7100, revenue: 7200, aiCost: 337, errors: 44 },
  { date: "Jun 7", users: 13200, scans: 7600, revenue: 7900, aiCost: 352, errors: 41 },
  { date: "Jun 8", users: 12800, scans: 7300, revenue: 7600, aiCost: 348, errors: 39 },
  { date: "Jun 9", users: 13600, scans: 8100, revenue: 8400, aiCost: 366, errors: 42 },
  { date: "Jun 10", users: 14200, scans: 8700, revenue: 9100, aiCost: 388, errors: 46 },
  { date: "Jun 11", users: 14820, scans: 9642, revenue: 9800, aiCost: 412, errors: 51 }
];

export const funnel: FunnelStep[] = [
  { name: "signup_started", users: 100000, conversion: 100 },
  { name: "signup_completed", users: 84200, conversion: 84.2 },
  { name: "scan_completed", users: 61100, conversion: 61.1 },
  { name: "report_viewed", users: 55700, conversion: 55.7 },
  { name: "paywall_viewed", users: 39600, conversion: 39.6 },
  { name: "purchase_completed", users: 7600, conversion: 7.6 }
];

export const retention: RetentionRow[] = [
  { cohort: "Jun 1", users: 9180, d1: 44, d7: 21, d30: 0 },
  { cohort: "Jun 2", users: 9840, d1: 46, d7: 22, d30: 0 },
  { cohort: "Jun 3", users: 10240, d1: 47, d7: 24, d30: 0 },
  { cohort: "Jun 4", users: 11080, d1: 49, d7: 25, d30: 0 },
  { cohort: "Jun 5", users: 11610, d1: 51, d7: 27, d30: 0 },
  { cohort: "Jun 6", users: 12490, d1: 53, d7: 0, d30: 0 },
  { cohort: "Jun 7", users: 13230, d1: 54, d7: 0, d30: 0 }
];

export const endpoints: EndpointMetric[] = [
  { endpoint: "/scan", p50: 820, p95: 1880, errorRate: 1.8 },
  { endpoint: "/improvement", p50: 640, p95: 1490, errorRate: 0.9 },
  { endpoint: "/best-version", p50: 2240, p95: 6100, errorRate: 3.4 },
  { endpoint: "/chat", p50: 1210, p95: 3420, errorRate: 0.7 },
  { endpoint: "/admin/analytics", p50: 390, p95: 970, errorRate: 0.2 }
];

export const highestCostUsers: HighCostUser[] = [
  { userId: "uid_9H2K...41", totalCost: 18.42, requests: 128, failedRequests: 1 },
  { userId: "uid_3DXP...02", totalCost: 14.08, requests: 94, failedRequests: 0 },
  { userId: "uid_7QMN...88", totalCost: 11.73, requests: 81, failedRequests: 3 },
  { userId: "uid_1BVA...19", totalCost: 9.64, requests: 66, failedRequests: 1 },
  { userId: "uid_4CJR...77", totalCost: 8.22, requests: 58, failedRequests: 2 }
];

export const insightRows = [
  { label: "Highest acquisition source", value: "TikTok organic", detail: "31% of new signups" },
  { label: "Most common scan failure", value: "poor_lighting", detail: "42% of failed quality checks" },
  { label: "Revenue leader", value: "Yearly Premium", detail: "68% of MRR" },
  { label: "AI spend driver", value: "Chat", detail: "54% of daily AI cost" }
];

export const pageMeta = {
  overview: {
    eyebrow: "Executive command",
    title: "AIScend Analytics",
    subtitle: "Live product, revenue, scan, retention, cost, and reliability signals for the internal team.",
    icon: ShieldCheck
  },
  acquisition: {
    eyebrow: "Growth",
    title: "Acquisition",
    subtitle: "Track signup quality, referral lift, activation, and the first meaningful scan journey.",
    icon: Sparkles
  },
  scan: {
    eyebrow: "Core loop",
    title: "Scan Analytics",
    subtitle: "Monitor scan volume, latency, image quality failure reasons, and report engagement.",
    icon: ScanFace
  },
  revenue: {
    eyebrow: "Monetization",
    title: "Revenue",
    subtitle: "Understand premium funnel health, MRR movement, refunds, and plan mix.",
    icon: CreditCard
  },
  retention: {
    eyebrow: "Compounding use",
    title: "Retention",
    subtitle: "Follow cohort strength across D1, D7, D30 and weekly engagement loops.",
    icon: TrendingUp
  },
  aiCosts: {
    eyebrow: "Unit economics",
    title: "AI Costs",
    subtitle: "Keep provider, scan, chat, and generation cost curves visible as volume scales.",
    icon: Bot
  },
  errors: {
    eyebrow: "Reliability",
    title: "Errors",
    subtitle: "Watch backend error rate, endpoint latency, and failure hot spots.",
    icon: Clock
  }
};

export function selectMetrics(labels: string[]) {
  return metricCards.filter((metric) => labels.includes(metric.label));
}
