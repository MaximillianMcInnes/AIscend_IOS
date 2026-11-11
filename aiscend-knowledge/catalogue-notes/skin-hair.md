# Miscellaneous pillar: skin, teeth, hair and grooming

For the pillars explainer. Sources: `topics/16-skincare.md`, `17-teeth-oral-care.md`, `11-hair-hair-loss.md`, `12-facial-hair-grooming.md` and the colouring part of `01-attractiveness-framework.md`. Forum material, not medically checked. Task ids live in `AIscend/Features/Knowledge/KnowledgeCatalogue+SkinTeeth.swift` and `KnowledgeCatalogue+HairGrooming.swift`.

## What it covers

"Miscellaneous" is colouring and health signals: clear, even skin; white teeth and healthy gums; hair that looks thick and cared for; a tidy beard and outline; and clothes in colours that suit you. None of it is bone, so this is the pillar where habits show results soonest.

Scan keys used: skin analysis (`acne`, `texture`, `pores`, `oiliness`, `hydration`, `dryness`, `redness`, `pigmentation`, `uneven_pigmentation`, `sun_spots`, `wrinkles` and the redness/irritation keys) and colouring (`seasonal_colour`, `skin_tone`, `undertone`, `contrast`, `hair_colour`). The scan has no teeth or hair-density keys, so those tasks are general habits. Haircut and beard tasks also tag harmony and dimorphism, because framing changes how `facial_thirds`, `fwhr`, `face_length`, `chin_length`, `lower_third_dominance` and `jaw_frontal_angle` read.

## What improves fastest

- **Same day:** a clean neckline and outline (`groom.beard-outline`, `hair.tidy-neck-sideburns`), stubble at the right length (`groom.stubble-length`), a colour by your face that suits you (`style.colour-near-face`, `style.three-colour-outfit`), soft lips (`skin.lip-balm`), fresh breath (`teeth.tongue-scrape`).
- **One haircut:** framing for your proportions (`hair.cut-for-thirds`, `hair.sides-tight-top-texture`), chin hair shaped for balance (`groom.beard-chin-balance`).
- **About two weeks:** whiter teeth (`teeth.whitening-strips`), calmer gums (`teeth.floss-daily`, `teeth.gum-check`), less dryness and shine (`skin.evening-cleanse`, `skin.morning-moisturise`).
- **Four to eight weeks:** fewer breakouts and smoother texture (`skin.hands-off-spots`, `skin.lower-sugar-swap`, `skin.gentle-exfoliate`, plus the Skin Labs actives). Track it with `skin.weekly-photo`.
- **Months, mostly prevention:** sunscreen (`skin.daily-spf`, `skin.reapply-spf-outdoors`) stops new spots and lines rather than removing old ones. Hairline tracking (`hair.shed-count`, `hair.hairline-photo`) tells you early whether to see a doctor (`hair.doctor-hair-loss`).

## What honestly can't change at home

- **Natural skin tone and undertone.** We don't offer lightening, darkening or "undertone" changes (R-29, R-39). Colour tasks pick clothes to suit your colouring; they don't rate it.
- **Deep acne scars, established wrinkles and deep nasolabial folds.** These need a dermatologist (`skin.see-dermatologist`). Home care stops them getting worse.
- **Genetic hair loss and beard density.** Grooming hides patchiness (`groom.patchy-keep-short`), but only treatment a doctor prescribes or supervises slows pattern hair loss.
- **Tooth shape, size and arch.** Only a dentist or orthodontist can change these (`teeth.dental-cleaning`). Veneers stay out of scope (R-37).
- **Eye colour** is taught in the eyes group, never as a task here.

## Held back from tasks

- **Prescription treatments:** tretinoin, isotretinoin, finasteride, dutasteride, oral minoxidil, hydroquinone (R-14). Each one only shows up as "talk to a doctor".
- **Topical minoxidil (over the counter):** held back. It means daily use for life, it can irritate the scalp, using it on the face conflicts with R-08, and it doesn't treat the cause. `hair.doctor-hair-loss` mentions it in the caution so the user decides with a doctor.
- **Scalp dermarolling and red light** (R-41), **at-home microneedling and peels** (R-35), oral castor oil, stemoxydine, clascoterone (R-40): too little evidence, or invasive.
- **Supplements** (collagen, vitamin A megadoses R-34, biotin): nutrition belongs to the body-composition group, and the doses in the source aren't safe to repeat.
- **High-strength peroxide tray whitening and laser whitening:** left to a dentist. Strips are the home option.
- **Niacinamide, retinol, BHA and benzoyl peroxide:** these already live in the Skin Labs planner (`DailyPlanRules`), which gates them by what the scan shows. They aren't duplicated here.
