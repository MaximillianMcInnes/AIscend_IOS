# Compound Tracking — Product Spec

Good inspo for a **minimal, dark, clinical / premium peptide dashboard**. Reverse-engineered into **(1) Navbar architecture** + **(2) What the dashboard communicates** — adapted for AIscend.

---

## 1. Navbar Breakdown

Bottom nav has **4 icons**.

| Icon | Meaning | AIscend Equivalent |
|------|---------|-------------------|
| Grid | Dashboard / Home | **Dashboard** |
| Atom | Protocols / Compounds | **Protocols** |
| List | Logs / Tracking | **Tracking / Journal** |
| Graph | Analytics | **Analytics / Progress** |

### AIscend Peptide Tracker Nav Structure

#### ① Dashboard

Main overview — *"How am I doing right now?"*

Contains:

- Active compounds
- Next dose
- Current weight
- Compliance streak
- Today's actions
- Alerts

Think: **mission control panel.**

#### ② Protocols

Detailed compound management.

Examples: Retatrutide, TRT, Accutane, Berberine, Creatine, Electrolytes.

Each protocol contains:

- Dosage
- Frequency
- Injection schedule
- Cycle length
- Start date
- Compound notes
- Side effects tracking
- Reminders

Example card:

```txt
Retatrutide
1 mg / week

Started:
May 12

Next Dose:
Tomorrow 8:00 PM

Week:
3 / 16

Compliance:
100%
```

#### ③ Tracking / Logs

Daily operational logging — *"what happened today?"*

**Dose log** — injected TRT, took Reta, supplements.

**Biometrics** — bodyweight, waist, blood pressure, fasting glucose, sleep, resting HR, bodyfat %.

**Symptoms** (slider UI):

```txt
Appetite: 2/10
Energy: 7/10
Nausea: 1/10
Mood: 8/10
Libido: 6/10
```

Very useful for peptides / TRT / GLP-1.

#### ④ Analytics

Data-heavy section — charts, trend engine.

Examples:

- Weight trend
- Appetite suppression
- Compliance %
- Dose response
- Protocol comparison
- Weekly averages

Could become very sticky.

---

## 2. Dashboard Breakdown

The dashboard does **5 jobs**.

### A. Identity / Context Layer

```txt
Tuesday, Oct 14
Welcome back, Alex
```

Purpose: orientation, personalization, recency cue.

For AIscend:

```txt
Good Morning, Max
Day 41 • Cutting Phase
```

or

```txt
Protocol Week 5
```

### B. Active Protocols Card

Largest component — **state summary**.

Current:

```txt
Reta — 1 mg
TRT — 100 mg
```

Shows: active stack, dosage, elapsed days.

**AIscend upgrade:**

```txt
ACTIVE PROTOCOLS

Retatrutide
1mg weekly
Week 4 / 16

TRT
120mg weekly
Week 12

Accutane
20mg daily
Day 29
```

Add: compliance ring, status indicator, next dose badge.

### C. Next Dose Card

High-priority operational action — *"what must I do next?"*

```txt
TRT
7:00 AM
```

**AIscend version:**

```txt
NEXT ACTION

Retatrutide
Tomorrow
8:00 PM
1 mg SC
```

Could include: countdown timer, tap to confirm taken, reminder state.

### D. Bodyweight Card

Simple KPI tile — critical for GLP-1 / peptides / TRT users.

```txt
149 lbs
↓ 1.0
```

**AIscend expansion** — metrics switcher (Weight, BF%, Waist, Sleep, Glucose) + mini sparkline:

```txt
149.0 lbs
▼1.2 this week
[mini chart]
```

### E. Weekly Calendar / Compliance

Shows **behavior completion** — green dots today; AIscend can track doses, logs, hydration, protocol adherence:

```txt
THIS WEEK
M ✓  T ✓  W ✓  T ○  F ✓  S —  S —
```

Or heatmap — GitHub-style compliance UI.

---

## 3. Missing Things to Add For AIscend

### Readiness Score

```txt
READINESS
86 / 100
Recovery Good
```

Based on: sleep, compliance, hydration, biomarkers.

### Risk / Safety Panel

```txt
Alerts
• Bloodwork due in 12 days
• Weight dropping rapidly
• Elevated BP trend
```

### Progress Snapshot

```txt
30 Days
−6.4 lbs
Compliance 94%
Appetite −42%
Sleep +18%
```

### Smart AI Insights

```txt
AI Insight
Weight loss slowed.
Consider:
• protein increase
• sleep optimization
• protocol review
```

---

## 4. Proposed Final IA

```txt
TAB BAR
Dashboard | Protocols | Tracking | Analytics

-------------------------

DASHBOARD
Greeting
Readiness Score
Active Protocols
Next Dose
Weight KPI
Weekly Compliance
AI Insight
Recent Logs
Alerts
```

Fits AIscend glass / premium / analytics-heavy aesthetic and connects to **hydration tracker, electrolyte system, routines, analytics, streaks, notifications** already in the app.
