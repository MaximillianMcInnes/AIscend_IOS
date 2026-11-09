# Learn with Cendi and contextual Premium discovery

Status as of 2026-11-03. Code lives in `AIscend/Features/Learn/`, tests in `AIscendTests/Features/Learn/LearnTests.swift`.

## What shipped

| Piece | Where |
|---|---|
| Lesson catalogue, topic areas, verified sources, offers | `LearnCatalogue.swift` |
| Progress, check answers, offer limits (UserDefaults, per account) | `LearnProgressStore.swift` |
| Library, lesson page, offer card, price terms, privacy footer | `LearnView.swift` |
| Entry points | More › Learn, Routine › Plan › "Lessons with Cendi", Routine "Guides and sources" sheet (other session), `aiscend://learn`, Cendi intro "Learn" point |
| Account deletion clears lesson progress | `AccountView` delete closure |

Every lesson has an objective, a short explanation, an example, one action (some link to Sleep, the Glow-Up plan or Today's routine), sources for health claims, a "Mark lesson as done" control and a visible done state. Six lessons have an optional one-question check.

## Lessons

| Topic | Lesson | Access | Sources (checked 2026-11-03) |
|---|---|---|---|
| Sleep & movement | Keep a steady sleep rhythm | Free | CDC About Sleep, NHS sleep tips, NHS Insomnia |
| Sleep & movement | How much movement a week | Free | NHS activity guidelines 19–64 |
| Skin | Wash your face without irritating it | Free | AAD Face washing 101 |
| Skin | Sun protection basics (safety) | Free | NHS Sunscreen and sun safety |
| Smile & oral care | Brushing that actually works | Free | NHS How to keep your teeth clean |
| Smile & oral care | Cleaning between your teeth | Free | NHS How to keep your teeth clean |
| Smile & oral care | Why regular check-ups matter | Free | NHS Take care of your teeth and gums |
| Face, posture & photos | Mewing: what the evidence says (safety) | Free | AAO "Is mewing bad for you?" |
| Face, posture & photos | Take fair progress photos | Free | Ward et al. 2018 (PMID 29494735) |
| Grooming & style | Hair dye: patch test first (safety) | Free | NHS 111 Wales Hair dye reactions |
| Grooming & style | Brief a barber for the cut you want | Premium | None needed (style tip, no health claims) |
| Hair care | Hair-care guide | **Future, no content** | Hidden in Release builds |

### Free vs Premium rule

- Technique, hygiene and safety lessons are always free. `LearnTests.safetyAndTechniqueAreNeverPremium` fails if a non-style lesson is marked Premium.
- Premium lessons only go deeper on optional style planning. There is one today.
- A locked lesson still shows its objective, says it's optional, and shows real prices and terms.

### Hair care

This is kept as `status: .future` with no body. Debug builds show it as "Future content · in preparation". Release builds hide it, because App Review has rejected "coming soon" placeholders before (Guideline 2.1, see `MoreHubTab.availableTabs`). Write the lessons, verify the sources, then flip it to `.ready`.

## Cendi's role

- Introduced as AIscend's app character who explains guidance from linked sources, helps plan and cheers on chosen habits. He's "not a doctor, dentist or dermatologist" and "can't diagnose anything". This appears on Learn › About me and in the intro's Learn point.
- Personalisation uses only the focus areas from Preferences › Goals (`model.analysisGoals`), and only to order topics. Lesson content is the same for everyone. "Review or change preferences" opens Preferences from Learn.
- Lines come from real state only: lessons done, a gap of 7+ days ("Nothing expired while you were away"), or all lessons finished. There are no streaks, guilt or countdowns.

## Contextual Premium offers

- **When:** only inside a lesson the user has marked done, and only lessons with an `offer`: the three smile lessons → Glow-Up plan (smile). The Premium barber lesson has no offer, because Premium users never see offers; its locked preview explains itself when opened.
- **What it says:** what the plan actually does, what's free (the starter plan really includes morning and evening brushing, a grooming tidy and weekly/monthly check-ins; see `GlowPlanSelector.starter`), and what it can't promise. It shows App Store prices (`Product.displayPrice` for weekly, yearly and monthly) plus the auto-renew and cancel terms. If prices haven't loaded, it says "Prices load from Apple on the plans screen".
- **Buttons:** "See Premium plans" (closes Learn, opens the existing paywall with the `.glowUpRoutine` feature and source `learn_<lesson>`), "Preview the free plan" (opens the Glow-Up plan), "Not now" and an X.
- **Limits (`LearnOfferRules`):** never for Premium users. At most 1 distinct Learn offer a day. "Not now" snoozes that offer for 30 days, and a second "Not now" retires it for good. These limits are separate from `PremiumNudgeScheduler`'s 2-a-day pop-ups.
- **Not used:** no "Cendi found a problem" copy, no urgency, no scan-based claims (Learn has no assessment). Nothing about relationships, status or income.

## Analytics (proportionate)

All events go through `AnalyticsManager.logEvent`. They carry no free text, answers, goals or health data.

| Event | Properties | Measures |
|---|---|---|
| `learn_opened` | completed count, days since last visit (capped at 60, −1 = first) | Returning comfortably after a break |
| `learn_lesson_opened` | lesson_id, pillar, locked | Interest |
| `learn_lesson_completed` | lesson_id, pillar, answered_check | Completing a chosen activity |
| `learn_check_answered` | lesson_id, correct | Understanding a lesson |
| `learn_action_opened` | lesson_id, link | Lesson leads to doing |
| `learn_source_opened` | lesson_id, source_id | Trust / verification |
| `learn_offer_shown` / `_dismissed` / `_plans_tapped` | offer_id, lesson_id | Offer relevance and annoyance |

Suggested success measures: lesson completion rate per opened lesson, check accuracy above 80%, share of `learn_action_opened` per completion, and returns after a 7+ day gap. For offers, watch the dismiss rate against the plans-tap rate, and treat a rising dismiss rate as a reason to cut offers. Don't optimise for daily opens or session length.

Reminder usefulness is **not measured yet**. That needs a product decision: perhaps a one-tap "was this reminder useful?" on the notification settings page rather than after actions (after-action prompts were removed on 2026-10-08).

## "Pillars of attraction": editorial review

The topic areas in Learn (Sleep & movement, Skin, Smile & oral care, Face/posture/photos, Grooming & style, Hair care) are **an editorial way to organise content, not established science**. The footer says so. The review found:

- There's no evidence base for a universal set of "pillars", and none for ranking people or features. Learn ranks nothing and scores nothing.
- What *is* well supported is narrower: sleep, activity, oral hygiene, sun protection and gentle skin care have health guidance behind them. Present them as health habits, not attractiveness levers.
- Style topics (cuts, photos) are experiments. They're labelled "Style tip, not health advice".
- Mewing is taught as an evidence check (AAO: no current research showing benefit, possible risks), not a technique.
- Excluded: extreme practices, anything implying race- or ethnicity-based ideals, and promises about dating, status or income.

## Findings to fix outside Learn

1. **Dead source link:** the `fda_hair_dye` URL in `GlowPlanSources` (`fda.gov/cosmetics/resources-consumers/cosmetics-safety-qa-hair-dyes`) returned 404 on 2026-11-03. The Glow Plan dye templates still cite it. Learn doesn't use it.
2. **Over-cited template:** Glow Plan `smile.checkup` says "the interval is your dentist's call" and warns about DIY whitening, citing `nhs_teeth_gums`. That page covers neither. The `oral.evening` "bleeding for more than a couple of weeks" safety line is also not on `nhs_teeth_clean`.
3. **Paywall headline tone:** existing paywall headlines ("Clear skin, with a plan made for you", "Watch your face actually change") promise outcomes. Learn's own offer card doesn't, but it hands over to that paywall. This is a product decision.
4. **Privacy copy:** `CendiIntroView` says sleep logs and Cendi's memory "stay on this iPhone". UserDefaults is included in iCloud/Finder device backups. That's not uploaded to AIscend, but it's worth saying "aren't uploaded to AIscend's servers" consistently. Learn's footer already words it that way.

## Open content and product decisions

- The source "books, guide and notes" mentioned in the brief weren't in the repo, so lessons were built only from material already in the app and pages verified on 2026-11-03. Send the documents and they can be turned into lessons the same way (claim → fetched source → test).
- More Premium lessons: decide whether you want any beyond style planning. The rule above caps what they can contain.
- More offers: the skin lessons could point to the personalised skin routine, but the free/Premium split of that feature needs confirming before copy is written.
- Onboarding: the topic areas are introduced in Cendi's post-sign-in intro. Whether the streamlined onboarding variant should also show them depends on the onboarding revamp plan.

## Future proposal: conversational recommendations (not implemented)

Do not build this as part of the current work. Recorded so it can be reviewed later.

- **Problem it would solve:** users with several goals don't know which lesson or routine step to do next, and fixed ordering by focus area is coarse.
- **Information needed, and why:** focus areas (already shared, to choose topics), lessons done and check results (to avoid repeats and to revisit misunderstood ones), and routine completions (to suggest the habit a lesson supports). It does **not** need location, ethnicity, photos, chat history or private conversations, and must not use them.
- **On-device vs server:** start on-device with rules over the data above. That's enough for "next lesson" choices. Use a server model only if free-text questions are added, and route those through the existing AI Coach with its consent screen (`AIscendChatDataConsent`).
- **Retention:** on-device inputs live with lesson progress and are deleted with the account. Any server prompts follow the AI Coach's existing retention, documented before launch.
- **User control:** a "Why this?" line on every recommendation, a reset in Learn, deletion with the account, and export alongside any future data-export feature.
- **Explanation and evaluation:** each recommendation names its inputs ("You finished brushing; next is cleaning between teeth"). Evaluate on completion and check accuracy, not time in app. Offline-review a sample for unsafe or appearance-ranking output before any rollout.
