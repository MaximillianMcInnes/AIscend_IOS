# Cendi design rules

## Observed (in code or recorded decisions)

- **Silhouette**: a round purple sphere-body with a face on the upper half, two mitten hands,
  soft contact shadow and an optional halo ring with an orbiting "ascend" spark. Reads as a
  circle at every size; keep it inside its square layout frame.
- **Colour**: deep purple body lit from upper left (palette in `rig-and-renderers.md`),
  lilac rim, pink blush. Every screen background is `#100822` via `AIscendBackdrop`, never black.
- **Face**: two large eyes that lead every move; each side has its own lid, lower lid and brow, and
  expressions are deliberately a little uneven. Smile is continuous, not swapped.
- **Personality**: warm, patient, encouraging, never sad or judging. "Waiting" is calm, a nod is
  for progress "never about what the answer was", reassurance is soft brows and a slow blink.
  Celebration is restrained (small lift, smiling eyes) except routine completion.
- **Contexts**: onboarding = rig at hero size with voice; routines / sleep / tracking = mascot
  with outfits (night cap for sleep, spa band for skin care, sweatband for training);
  companion rows at 40–46 pt with `showsHalo: false`.
- **Use `CendiView`/`CendiCharacter`, never raw `AIscendMascot`** in new UI; no content under
  the status bar; no wrapped numbers next to Cendi (recorded UI-pass decisions).
- The app icon is the white "A with up-arrow" brand mark on purple, **not** Cendi. Do not swap
  Cendi into the app icon without the user's approval.

## Proposed improvements (not approved designs — ask first)

- Move remaining screens from the flat mascot to the rig so Cendi looks the same everywhere,
  keeping a static rig snapshot for widgets.
- Map mascot moods to rig expressions one-to-one (e.g. waiting → reassurance, thinking →
  thoughtfulness, celebrating → happiness + celebrate act) when migrating.
- Final costume art for the eight roles; current outfits are vector stand-ins.
- Small-size pass: at ≤ 46 pt drop brows/cheeks and thicken the eye shapes.

## Motion timing reference (from existing acts/reactions)

| Beat | Typical duration | Easing |
|---|---|---|
| Tap acknowledgement | 0.3–0.4 s | squash 0.84 → spring overshoot → 1 |
| Small success | ~0.6 s | crouch, hop, settle |
| Mood blend (`settle`) | ~0.5–0.8 s | `smooth` |
| Wave | ~1.2 s | arm `back`, wrist flicks |
| Role swap (welcome) | 0.2 s in + 0.5 s spring out | easeIn / spring(0.5, 0.6) |
| UI press feedback | immediate haptic, ≤ 0.25 s visual | spring(0.35, 0.6–0.75) |
