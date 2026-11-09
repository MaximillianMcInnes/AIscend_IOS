# AIscend Knowledge Base — Index

A cleaned, searchable edition of the AIscend notes document, for future app development. The source is `../AIscend_notes.rtfd` (unchanged), converted to `source/aiscend-notes.txt`. All content is forum and article material, reported as the sources stated it. It has **not been medically verified** and is not medical advice.

## Files at a Glance

| File | What it is |
|---|---|
| [cleaned-master.md](cleaned-master.md) | The whole cleaned edition in one file, organised by topic. The topic files below are split from it. |
| [topics/](topics/) | 17 topic files (listed below) |
| [review-needed.md](review-needed.md) | 41 open items: contradictions between sources, risky advice that was kept, and ambiguous content held back. **Start here before building features.** |
| [change-log.md](change-log.md) | What was removed or merged and why (hardmaxxing, duplicates, slurs, promo) |
| [coverage-map.md](coverage-map.md) | Every source line range → its destination topic, the passage it merged into, its removal reason, or its review ID |
| [progress.md](progress.md) | The chunk list and processing status |
| `source/` | Plain-text working copy of the notes plus SHA-256 hashes of the original |
| `work/` | Intermediate per-topic sections and the raw coverage table used to build everything |
| `scripts/` | Rebuild and verification scripts (see the end of this page) |

## Topics

| # | Topic | What it covers | Words |
|---|---|---|---|
| 01 | [Attractiveness Framework, Facial Ratios and Colouring](topics/01-attractiveness-framework.md) | The five pillars and their weights, the "miscellaneous" pillar, striking features, the five facial ratios and lens distortion, photo standards, colouring "laws", fashion colour, and reference links flagged for the app | ~1,700 |
| 02 | [Dimorphism, Archetypes and Voice](topics/02-dimorphism-archetypes-voice.md) | Sexual dimorphism vs youth/health indicators, "maesthetic", height, hair colour, body hair, muscle, the male archetype spectrum, deep voice | ~2,850 |
| 03 | [Mental Frame, Depression and Social Confidence](topics/03-mindset-confidence.md) | The depression–isolation loop, a four-phase recovery protocol, a daily protocol | ~530 (short) |
| 04 | [Sleep](topics/04-sleep.md) | Why sleep matters, the circadian clock, non-negotiables, position, naps, melatonin, apnea, environment, blue light, supplements, the ideal circadian day | ~2,550 |
| 05 | [Facial Structure, Hollow Cheeks and Angularity](topics/05-facial-structure-angularity.md) | Ogee curve, malar/gonion/canine fossa/maxilla/hyoid anatomy, measuring facial growth, hormones, the angularity guide and its cautions | ~2,700 |
| 06 | [Debloating](topics/06-debloating.md) | Causes, water and electrolytes, diet, exercise, hormone checks, drainage, facial exercises, supplements | ~1,500 |
| 07 | [Fat Loss, Training and Nutrition](topics/07-fat-loss-training-nutrition.md) | The 10–12% target, CICO, PSMF, water fasting, maintenance calories, training variables and exercise choice, dietary guidelines | ~1,500 |
| 08 | [Eye Area: Anatomy, Canthal Tilt and Under-Eyes](topics/08-eye-area-under-eyes.md) | Eye-area anatomy, canthal tilt, PFL/PFH, spacing illusions, infraorbital and orbital vector, under-eye colour and dark circles, upper lid | ~1,500 |
| 09 | [Brows, Lashes, Eye Colour and Sclera](topics/09-brows-lashes-eye-colour.md) | Ideal brows and grooming, lashes, eye colour and genetics, whiter sclera, squinching, a personal routine log | ~2,050 |
| 10 | [Nose](topics/10-nose.md) | The "big nose" myth, nasion, Goode method, the 4-angle analysis, facial thirds/fifths, landmarks, subunits, skin thickness, structure, light reflexes, tip types, deformities | ~2,450 |
| 11 | [Hairline and Hair Loss](topics/11-hair-hair-loss.md) | Temple points, square hairline, natural hairline anatomy, the hair cycle, causes, diagnosis, hormones, treatments and "scams", plans, minoxidil in depth | ~2,650 |
| 12 | [Facial Hair and Grooming](topics/12-facial-hair-grooming.md) | Stubble research and tools, growing facial hair, minoxidil for beard and brows, hair dye, home haircuts, neck shaving | ~1,650 |
| 13 | [Jaw, Chin and Lips](topics/13-jaw-chin-lips.md) | Jaw angles, masseters, lips, the "no-cope" jaw thread, mandibular-development routine, a lower-third guide, the masseter insertion test, a speculative chewing thread | ~2,200 |
| 14 | [Mewing, Chewing and Facial Symmetry](topics/14-mewing-chewing-symmetry.md) | Tongue posture, swallowing, nasal breathing, symmetry studies and causes, the twin study, prevention habits, nutrition for facial development, whole-body symmetry | ~2,200 |
| 15 | [Posture, Neck Training and Fascia](topics/15-posture-neck-fascia.md) | The posture chain, anterior pelvic tilt fixes, the hip-flexor test, neck position, a full neck-training guide, fascia and facial massage | ~2,450 |
| 16 | [Skincare, Collagen, Acne and Nasolabial Folds](topics/16-skincare.md) | Collagen science and actives, the "model skin" guide, the daily routine, nutrition for skin, acne treatment and scars, nasolabial folds | ~2,650 |
| 17 | [Teeth, Gums and Oral Care](topics/17-teeth-oral-care.md) | Brushing, flossing, tongue scraping, whitening methods, enamel, smile aesthetics, gum disease | ~1,500 |

## Read These Together

- **A face-scan or results feature:** 01 (ratios, pillars, photo standards) → 05 (structure) → 08 + 09 (eyes) → 10 (nose) → 13 (jaw).
- **Leaning out the face:** 07 (fat loss) → 06 (debloating) → 05 (angularity cautions) → 04 (sleep).
- **Daily routine / Today plan content:** 03 (daily protocol) → 04 (sleep) → 16 (skincare routine) → 17 (oral care) → 15 (posture) → 14 (mewing and chewing).
- **Hair:** 11 (scalp hair) → 12 (facial hair and grooming) → 09 (brows and lashes).
- **Masculinity and presentation:** 02 (dimorphism, voice) → 01 (colouring) → 12 (grooming) → 15 (neck).
- **Skin and under-eyes:** 16 → 08 (under-eye section) → 06 (bloat).

## Conventions

- **⚠️ R-xx** = an entry in `review-needed.md`. The biggest themes there: conflicting numbers between sources (water, sodium, protein, caffeine cutoff, sleep position, sunscreen SPF), adult bone-change claims (mewing, chewing, symmetry), and prescription drugs or skin-colour interventions that were held back.
- **"(… removed)"** notes mark where hardmaxxing or unsafe content was cut, so each section still reads coherently.
- Each topic file opens with links to related topics; inline "see …" references link to a concept's primary home.
- Hidden `<!-- src: Lx-y -->` comments trace text back to source lines.

## Rebuilding and Checking

```bash
python3 scripts/build.py              # work/sections → cleaned-master.md → topics/ (asserts topics == master)
python3 scripts/make_coverage_map.py  # work/coverage.tsv → coverage-map.md
python3 scripts/check_coverage.py     # every non-blank source line covered exactly once
python3 scripts/check_numbers.py cleaned-master.md   # number+unit tokens from retained ranges present in the cleaned text
python3 scripts/check_links.py        # relative links and anchors resolve
shasum -a 256 -c source/original-sha256.txt          # run from the AIscend_IOS folder: original unchanged
```
