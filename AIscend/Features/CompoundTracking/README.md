# Compound Tracking

Peptide / protocol tracker for AIscend — minimal, dark, clinical / premium dashboard.

## Docs

- **[PRODUCT_SPEC.md](./PRODUCT_SPEC.md)** — navbar IA, dashboard jobs, and proposed screen structure (source of truth for v1).

## Code layout

| Path | Purpose |
|------|---------|
| `CompoundTrackingTab.swift` | Bottom nav destinations |
| `CompoundTrackingModels.swift` | Domain types (protocols, doses, logs, analytics) |
| `CompoundTrackingRootView.swift` | Tab shell (not wired into `MainTabContainer` yet) |
| `Dashboard/` | Mission-control overview |
| `Protocols/` | Compound / stack management |
| `Tracking/` | Daily dose, biometric, and symptom logs |
| `Analytics/` | Trends and compliance charts |

## Integration notes

Connects naturally to hydration, electrolytes, routines, streaks, notifications, and chat insights elsewhere in AIscend. Wire `CompoundTrackingRootView` from More or a dedicated entry when ready.
