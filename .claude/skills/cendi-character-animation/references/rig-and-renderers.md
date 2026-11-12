# Cendi rig and renderers (observed in code, 2026-11-05; range pass 2026-11-11)

## CendiRig (`AIscend/Features/Cendi/CendiRig.swift`)

`CendiRigPose` channels (all `CGFloat`, listed in `CendiRigPose.channels`):

- Body: `bodyX`, `hop` (fractions of size), `lean` (deg at base), `squash` (1 = rest)
- Gaze/head: `gazeX`, `gazeY` (-1…1, negative = left/up), `headFollow` (0…1),
  `headYaw`, `headPitch` (+ = chin down), `headRoll` (deg)
- Face: `lidL/R`, `squintL/R` (lower lid / smile cheek push), `browL/R`, `browWorry`,
  `eyeWide`, `smile`, `mouthOpen`, `mouthSkew`, `cheek`
- Hands (CendiArm mittens): `armLAngle/RAngle` (deg from up, rest 158), `armLReach/RReach`
  (rest 0.66), `handL/R` (wrist), `chinHand`, `faceHandR`, `faceHandLift`
- Props/FX: `sparkle`, `glassesOff`, `propTurn`, `zzz`
- Added 2026-11-11: `faceHandCover` (front right mitten goes to the middle of the face: facepalm,
  glasses push), `specs` (square reading glasses fade on when the outfit has none), `glassesSlip`
  (frames slide down the nose; any outfit's glasses), `sweat` (bead at the right temple)

Rig limits — say these plainly instead of faking them:
- No teeth/tongue/phoneme mouth shapes: speech is jaw opening only.
- No fingers: hands are mittens with a wrist turn.
- Mascot flex/cheer use its single wave arm; there is no fitness prop on the mascot (the
  `.training` sweatband is its fitness look).
- No legs or torso bend beyond `lean`/`squash`; no true 3D mesh — yaw is projected onto a sphere
  and looks wrong past about ±0.8.
- Outfits are vector stand-ins drawn in `CendiOutfits.swift`, not final art.

Expressions (`CendiExpression`, CaseIterable): attention, curiosity, reassurance, thoughtfulness,
happiness, listening, sleepy, proud, determined, surprised, unimpressed (playful only, never at a
result), nerdy (specs on), laughing (chuckles in bursts while idle), sheepish (sweat, looks away,
sways), excited (bounces while idle).

Idle beats (`CendiRigPlayback.idleBeat(at:settle:)`): once an act lands, each 7 s slot has a 50%
chance of one 2.2 s beat — lookAround, sigh, fidget, browFlick — picked from `AIscendMascot.noise`,
so it is deterministic and needs no timers. None while `.thoughtfulness`; `.sleepy` only sighs.
Mood loops live in `addMoodIdle` (laughing / excited / sheepish).

Playback: `CendiPerformance` = tracks of `CendiKey`s with `CendiEase` (smooth, out, in, back).
`CendiRigPlayback.frame(at:animated:)` adds idle glances, breathing (`sin(t·2π/3.9)`) and
blinks (`CendiRigPlayback.blink(at:)`). Starting an act captures `basePose(at: now)` and blends.

Renderer: `CendiRigRenderer.draw` in a `Canvas` 1.7× the layout size (layout frame never
changes; drawing overflows). Arms and front mittens are separate SwiftUI views layered around
the canvas in `CendiCharacter.figure`.

Palette constants in `CendiRigRenderer`: `bodyLight #A17ADD`, `bodyMid #6435A5`,
`bodyDark #38204F`, `contour #2A1640`, `rim #D2BEFF`, blush `rgb(1.0, 0.5, 0.78)`; halo tint
`AIscendTheme.Colors.accentGlow`. Light from upper left; lilac rim for separation on `#100822`.

Acts (`CendiPerformances.swift`): settle, rigDemo, entrance, wave, introduce(toward:),
lookToward, acknowledge, thinkThenHappy, reassure, demonstrateScan, celebrate, handToChest,
role(CendiOutfit), strike(CendiOutfit), journey(CendiJourneyAct).
Everyday acts (`CendiExpressiveActs.swift`, settle in brackets): facepalm [sheepish], shrug,
mittenPump [proud], nodYes [happiness], shakeNo, gasp, laugh [happiness], flex [proud],
pushGlasses [nerdy], yawn, peekIn [happiness; starts off-frame right via `from`], jumpCelebrate
[happiness; biggest, hop −0.2], bounceBack [determined; short slump, never ends sad].
Outfits: none, water, nutrition, skin, sleep, chat, peptide, style, voice, fitness (red tank +
bolt, red/white sweatband, dumbbell in the right mitten, `.trainer` tone, idle toe-bounce + sweat;
role = two curls then a double-biceps flex, strike lands in the flex at 2.35 s, settles proud).

## CendiView + AIscendMascot

- `AIscendMascot.Mood`: happy, scanning, thinking, celebrating, waiting, uneasy, mogging,
  surprised, curious, proud, dizzy, sleepy, growing, laughing (> < eyes), determined (low lids,
  slanted brows), sheepish (looks away, sweat), unimpressed (flat lids, flat mouth), excited
  (star-glint eyes, bounce).
- `AIscendMascot.Outfit`: none, sleep, skincare, training.
- Reactions (`CendiReactions.swift`): priority tap 1 < greeting/welcomeBack/wave/encourage/
  laugh/gasp/nod/headShake/bounceBack 2 < smallSuccess/flex/cheer 3 < routineComplete 4; tap and
  smallSuccess rotate 3 variants. flex = workout/Health milestone, cheer = streak/record,
  bounceBack = missed day/restart (sheepish → determined → proud).
- Shared with the widget extension (`AIscendShared/Cendi`), so it must stay widget-safe.

## CendiVoice (`AIscend/Features/Cendi/CendiVoice.swift`)

`AVSpeechSynthesizer.write` → PCM (observed: 1 ch, 22 050 Hz, Float32 on macOS) →
`CendiVoiceAudio.downmix` (average, clamp) → `centredStereoWAV` (16-bit, L = R) →
`AVAudioPlayer`. Loudness envelope at 60 Hz drives `mouth(at:)`. Session: `.ambient`,
`.default`, `.mixWithOthers`, set once (same as `AIscendSound`), so the silent switch mutes it.
Do not use `AVAudioEngine` for UI audio (1.2.2 (6) crashed in `AVAudioPlayerNode.play()`).

## Missing for production-quality character work

- A 3D model/skeleton does not exist; a SwiftUI skill cannot supply one. A real 3D Cendi needs a
  modelled, rigged asset (e.g. USDZ with blend shapes) and a RealityKit renderer — a design
  decision the user has not made.
- No phoneme/viseme data from the synthesizer is used (`toMarkerCallback` returned no markers in
  testing), so lip-sync stays amplitude-based.
- No approved final costume art; outfits are placeholders.
