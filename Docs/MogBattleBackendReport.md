# Mog Battle backend report: `/api/mog_battle`

**For:** the agent working on `aiscend-backend-v2`
**Date:** 2026-09-24
**Source:** one real battle from the iOS dev build (1.2.1), request `F4D1C584-E313-4246-ACEB-1EE96E45FA72`, user `ouFKhN5krDMCDeNj47K7sCuURv52`.
**Endpoint:** `POST https://aiscend-backend-v2-764650279068.europe-west1.run.app/api/mog_battle`

The request succeeded (HTTP 200, 41,102 bytes, `winner: image_2`, overall 26.56 vs 31.19). The problems are in the numbers and in the shape of the response. They are ordered by user impact. Each one lists the evidence, the likely cause, the fix to make, and how to check it.

---

## 1. Dimorphism is 0 for both people

**Evidence:** `breakdown.image_N.scores.dimorphism = 0` for both photos, although all 12 dimorphism metrics have normal values (e.g. `fwhr` 1.651 / 1.678, `bigonial_width` 88.8 / 90.1).

**Likely cause:** dimorphism is measured against a sex, and no sex was known. Until now the app always sent `Gender1: null, Gender2: null`, and the response has no `gender_profile`. It looks like the backend scores a missing sex as 0 instead of reporting "not scored".

**Fix:**
- Read `Gender1` / `Gender2` from the request. From this app release they are sent as `"male"`, `"female"`, or left out.
- Echo the value used in `breakdown.image_N.gender_profile`.
- When sex is unknown, return `"dimorphism": null`, not `0`. Also leave it out of `overall`, or re-weight `overall` without it.

**Check:** the same photo pair with `Gender1/2: "male"` gives a non-zero dimorphism that differs between the two photos. With no gender, it gives `null`.

## 2. Symmetry is 0 and 6.25 even though the faces are fairly symmetric

**Evidence:** `scores.symmetry` = 0 and 6.25. The raw asymmetry values are small: `symmetry.global` 0.034 / 0.038, `nose` 0.0066 / 0.0043, `eyes` 0.016 / 0.0096.

**Likely cause:** the scoring thresholds expect a different unit or scale from the one the geometry step produces. For example, the thresholds may assume pixel or degree deviations while the values are normalised ratios. Or a single outlier term dominates: `eye_height` 0.30 / 0.19 and `eyebrow_tilt` 1.27 / 2.40 (degrees?) are far larger than the other terms.

**Fix:** check the units of each symmetry term against the thresholds used to score it. Score each term on its own scale before combining. Return `null` for any term that can't be computed.

**Check:** a photo with near-zero asymmetry scores above 60. The two photos above get clearly different, non-zero scores.

## 3. Angularity is 100 for both people

**Evidence:** `scores.angularity = 100` for both, even though the inputs differ (`chin_angle` 152° vs 161°, `jaw_frontal_angle` 112.5° vs 125.0°, `mandibular_slope` 33.7° vs 27.5°).

**Likely cause:** the score is clamped. Every input passes the thresholds, so it sits at the maximum.

**Fix:** re-check the angularity thresholds so that ordinary faces fall across the whole 0–100 range.

**Check:** these two photos no longer both score 100.

> **What the app does for #1–#3 in the meantime:** when both people score exactly 0, or both exactly 100, in the same category, the Core scores panel shows "—" with a note. A `null` shows as "—". Whatever the backend returns for `overall` is still shown as-is and still decides the winner, so bad category scores still distort the headline result.

## 4. The same measurement appears in several groups with different meanings

**Evidence:** `jaw_frontal_angle` is **112.55** in `metric_groups.dimorphism` and **79.01** in `metric_groups.harmony` for the same photo. `fwhr`, `bigonial_width`, `bitemporal_width`, `lower_third_proportion`, `width_height` and `eyebrow_tilt` also repeat across groups. `eyebrow_tilt` in `harmony` is the brow angle (4.09°), but in `symmetry` it's a left–right difference (1.27).

**Fix:** give each distinct measurement one canonical key. If a group needs a different definition, use a different name, e.g. `jaw_frontal_angle_dimorphism`. Identical values shouldn't be repeated across groups.

**What the app does now:** if a key appears in several groups, it keeps the first by this priority: `harmony`, then `eyes`, `angularity`, `dimorphism`. Symmetry entries are namespaced as `symmetry_<key>`.

## 5. Metrics have values but no scoring information

**Evidence:** every metric is only `{"value": x}`, with no unit, ideal range, direction or points. Because of this, the app currently hardcodes ideal ranges for about 20 metrics (`AIscend/Features/MogBattle/Models/MogBattleHarmonyReference.swift`). The other metrics are shown as "measured only".

**Fix:** where the backend knows it, add these optional fields to each metric object inside `metric_groups`. The app already reads them, and they override its built-in rules:

| field | example | meaning |
|---|---|---|
| `unit` | `"degrees"`, `"%"`, `"ratio"` | unit of `value` |
| `ideal_range` | `[84, 95]` or `{"min":84,"max":95}` | inside the range is best; distance to the nearest edge decides the comparison |
| `ideal_target` | `89.5` | closest to this value wins |
| `scoring_direction` | `"higher_is_better"` / `"lower_is_better"` | for metrics with no ideal |
| `points` | `7.5` | backend points; higher wins, and this beats every other rule |
| `supported` | `false` | the metric couldn't be measured; `reason` explains why |
| `counts_toward_total` | `false` | show the metric but don't count it |

Ranges must be for the sex in `gender_profile`.

## 6. Some values use a different scale or definition from the rest of the app

- `harmony.midface_ratio` = 0.517 / 0.523. The app's reference range and the regular face scan use about 0.93–1.05. The app currently leaves it unscored. Either align the definition or document it and send an `ideal_range`.
- `facial_thirds_*` are fractions (0.30, 0.31, 0.39), while the regular face scan uses percentages. That's fine, but keep it consistent.
- Naming differs from the face-scan API: `chin_to_philtrum` vs `chin_to_philtrum_ratio`, `lower_upper_lip_ratio` vs `lower_lip_to_upper_lip_ratio`, `width_height` (face length/width), `mandibular_slope` (≈ `jaw_slope`). The app maps these names today. Using one shared naming scheme would remove that mapping.

## 7. The response repeats the analysis four times and exposes server paths

**Evidence:** the same per-image analysis appears in `breakdown`, `comparison_breakdown`, `data.breakdown`, and again in `image_1/2.analysis` (plus `ratios` and `mog_battle_*` copies). That is why the response is 41 KB. It also includes server temp paths: `image_path`, `json_path` and `json_files` (e.g. `/tmp/aiscend/aiscend_mog_battle_kvsalzx4/...`).

**Fix:** return only:
```json
{
  "success": true,
  "status": "success",
  "winner": "image_1" | "image_2" | "draw",
  "confidence": 0.55,
  "overall_scores": {"image_1": 26.56, "image_2": 31.19},
  "score_difference": 4.63,
  "breakdown": {
    "image_1": {
      "gender_profile": "male",
      "geometry_version": "2026-08-landmark-calculations-v1",
      "scores": {"overall": 26.56, "harmony": 16.4, "dimorphism": null, "symmetry": 0, "angularity": 100},
      "metric_groups": { "harmony": { "canthal_tilt": {"value": 1.73, "unit": "degrees", "ideal_range": [5, 8.5]} } }
    },
    "image_2": { ... }
  }
}
```
Remove all `/tmp` paths. The app reads `breakdown` first. If `breakdown` is missing, it falls back to `image_N` and `image_N.analysis`, then `comparison_breakdown`, then `data.breakdown`. So dropping the copies won't break older app builds that still read `breakdown`.

## 8. `json_data` is empty placeholders

**Evidence:** every field in `json_data.front_profile.*` and `json_data.Scores.*` is `"N/A"`, and `landmark_scores.*` is `null`. The app doesn't use these fields.

**Fix:** remove `json_data` from the Mog Battle response, or fill it in properly.

## 9. Other failures in the same session log (not part of Mog Battle)

- `POST https://aiscend-referral-764650279068.europe-west1.run.app/referrals/create-code` failed with `NSURLErrorDomain -1005` ("The network connection was lost"). This is worth checking in the Cloud Run logs: the service may be closing idle connections or crashing mid-request.
- A TLS handshake failed with `CERTIFICATE_VERIFY_FAILED` on connection C11 at 12:43:26. The log doesn't show the host. Check which service it was.

---

## Priority order

1. Dimorphism and gender handling (#1). The app now sends the gender, so this should be quick to verify.
2. Symmetry scale (#2) and angularity clamp (#3). Together with #1, these are why `overall` looks low and unreliable.
3. Per-metric `unit` / `ideal_range` / `scoring_direction` (#5) and one canonical key per measurement (#4).
4. Trim the payload and remove `/tmp` paths (#7), and drop `json_data` (#8).

## App state as of this report

- Sends `Gender1` / `Gender2` (`"male"` / `"female"`, or left out) from a picker on the battle review screen.
- Uses the gender echoed in `gender_profile`, falling back to the gender it sent.
- Headline winner: decided by `breakdown.image_N.scores.overall`. Ratio comparisons only explain it.
- Reads optional scoring fields from both `metric_groups` and `ratio_rankings`.
- Hides a category that is 0/0 or 100/100 for both people. `null` shows as "—".
- Relevant files: `AIscend/Features/MogBattle/Models/MogBattleResultModels.swift` (decoding) and `Models/RatioBattleModels.swift` (normalisation and built-in rules).
