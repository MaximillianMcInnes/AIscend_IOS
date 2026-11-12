---
name: cendi-character-animation
description: Design and animate Cendi, AIscend's purple companion, using the app's real renderers (CendiRig facial rig, CendiView/AIscendMascot), acts, reactions, outfits and voice. Use whenever you draw, pose, animate, voice or restyle Cendi, add a Cendi state or reaction, put Cendi on a new screen or widget, or touch CendiVoice / Cendi audio.
---

# Cendi character design and animation

Cendi is drawn in code, not from image files. There are **no Cendi PNG, SVG, 3D model,
skeleton or animation-clip assets** in this project. Every Cendi pixel comes from
SwiftUI `Canvas`/`Path` drawing. Do not invent asset paths, export formats or rig bones.

Read `references/rig-and-renderers.md` before changing pose channels, acts or renderers,
and `references/design-rules.md` before changing how Cendi looks.

## Two renderers (observed, and the main styling inconsistency)

| Renderer | File | Used by | Model |
|---|---|---|---|
| `CendiCharacter` on `CendiRig` | `AIscend/Features/Cendi/CendiCharacter.swift`, `CendiRig.swift`, `CendiPerformances.swift`, `CendiOutfits.swift` | Onboarding (welcome, Meet Cendi, face-scan tips, account hand-off), scan capture | Pseudo-3D facial rig: lit sphere head, projected features, 35 float channels, keyframed acts |
| `CendiView` on `AIscendMascot` | `AIscend/Features/Cendi/CendiView.swift`, `CendiReactions.swift`, `AIscendShared/Cendi/AIscendMascot.swift` | The rest of the app (Routine, Sleep, Tracking, Learn, recap, results, paywall) and widgets (`AIscendWidgets/Widgets/CendiWidgets.swift`) | Flat mood-swap mascot + `KeyframeTimeline` body reactions |

The two look different (rig: deeper purple sphere, lids, brows; mascot: flatter face, mood
swaps). Do not add a third renderer. New hero/onboarding work goes on the rig. Moving the rest
of the app to the rig is a **proposed** improvement, not done; it needs a widget-safe rig path
because widgets cannot run `TimelineView(.animation)`.

## Choosing what to use

- Resting mood on the rig: `CendiExpression` — `attention`, `curiosity`, `reassurance`,
  `thoughtfulness`, `happiness`, `listening`, `sleepy`, `proud`, `determined`, `surprised`,
  `unimpressed`, `nerdy`, `laughing`, `sheepish`, `excited`. Pass as `expression:`; changing it
  blends (`CendiAct.settle`).
- One-off gesture on the rig: `CendiCue(CendiAct…)`; a new cue id replays it.
  Acts: `entrance`, `wave`, `introduce(toward:)`, `lookToward`, `acknowledge`,
  `thinkThenHappy`, `reassure`, `demonstrateScan`, `celebrate`, `handToChest`, `role(outfit)`, `strike(outfit)` and the everyday acts (facepalm, shrug, mittenPump, nodYes, shakeNo, gasp, laugh, flex, pushGlasses, yawn, peekIn, jumpCelebrate, bounceBack).
- Mascot screens: `CendiView(mood:state:event:)`; `CendiState` = idle / curious / thinking;
  `CendiEvent(CendiReaction)` = tap, smallSuccess, routineComplete, greeting, welcomeBack,
  wave, encourage, laugh, gasp, nod, headShake, bounceBack (2), flex, cheer (3). New moods: laughing, determined, sheepish, unimpressed, excited.
- Speaking: `CendiVoice.say(parts, caption:)` and pass `voice:` to `CendiCharacter`; the jaw
  follows the clip loudness. This is amplitude lip-flap, **not** phoneme visemes — say so.

## Animation rules (enforced by existing code — keep them)

1. **One at a time.** Rig: a new act blends from the current pose (`CendiRigPlayback`).
   Mascot: `CendiReactionArbiter` — stronger replaces weaker, equal/weaker is dropped, nothing
   queues. Never build a queue of reactions.
2. **Eyes lead, head follows** (`headFollow`), body last. Anticipation → action → settle;
   squash stays within ~0.84–1.1 and is anchored at the base.
3. **Idle is procedural**: breathing (3.9 s), uneven blinks, held glances. No timers; time
   comes from `TimelineView(.animation)`.
4. **Pause offscreen**: the rig's timeline pauses on `aiscendIsScrolling`, scroll visibility and
   `scenePhase != .active`. Any new looping view must do the same.
5. **Reduce Motion**: rig shows each act's resting face with a 0.25 s fade; mascot holds the
   reaction's `keyFace`. No movement.
6. **Cleanup**: any `Task` you start for a reaction or a scripted performance is stored, cancelled
   on replace and on `onDisappear`, and checks `Task.isCancelled` after every sleep.
7. **Voice**: one line at a time (cancel-and-replace). Muting mid-line must still finish the
   line on a reading-time estimate so scripted performances never stall.
8. **Essential taps stay immediate**: haptic + state change happen synchronously; Cendi's reaction
   is decoration and may be dropped.

## Checklist before you ship a Cendi change

- [ ] Uses an existing channel/act/reaction, or adds one in the files above with a test in
      `AIscendTests/Features/Cendi/`.
- [ ] Rapid taps: no growing task count, no overlapping speech, settles to a valid rest pose.
- [ ] Reduce Motion path checked; VoiceOver label is "Cendi" (+ `.isButton` only when tappable).
- [ ] Looks right on `#100822` (see `memory: deep_purple_canvas`), at 40 pt and 220 pt.
- [ ] Preview with DEBUG launch args `--cendi-rig-prototype` (rig sliders, every outfit, frozen
      beats) or `--cendi-playground` (mascot reactions).
