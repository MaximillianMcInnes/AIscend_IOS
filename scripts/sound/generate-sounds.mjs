#!/usr/bin/env node
// Renders every AIscend sound palette from code. This file is the source of truth:
// edit a recipe here, run `node scripts/sound/generate-sounds.mjs`, and it rewrites
//   AIscend/Resources/Sounds/aiscend_<cue>_<n>.wav   (shipped palette, Ceramic & String)
//   Docs/SoundPlayground/wav/<palette>/<cue>_<n>.wav (all palettes, for listening)
//   Docs/SoundPlayground/sounds.js                    (playground bundle + manifest)
//   Docs/SoundPlayground/cue-map.md                   (trigger, duration, level per cue)
// No samples, no TTS: modal resonators, Karplus–Strong strings and filtered noise only.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const SR = 48000;
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const T = (s) => Math.round(s * SR);
const TAU = 2 * Math.PI;
const cents = (c) => Math.pow(2, c / 1200);

// ---------------------------------------------------------------- DSP primitives

function mulberry32(a) {
  return () => {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function noise(n, seed) {
  const r = mulberry32(seed);
  const o = new Float32Array(n);
  for (let i = 0; i < n; i++) o[i] = r() * 2 - 1;
  return o;
}

function coeffs(type, f, Q = 0.7071) {
  const w = (TAU * Math.min(f, SR * 0.45)) / SR, c = Math.cos(w), s = Math.sin(w), al = s / (2 * Q);
  let b0, b1, b2;
  if (type === 'lp') { b0 = (1 - c) / 2; b1 = 1 - c; b2 = (1 - c) / 2; }
  else if (type === 'hp') { b0 = (1 + c) / 2; b1 = -(1 + c); b2 = (1 + c) / 2; }
  else { b0 = al; b1 = 0; b2 = -al; } // band-pass, 0 dB peak
  const a0 = 1 + al;
  return [b0 / a0, b1 / a0, b2 / a0, (-2 * c) / a0, (1 - al) / a0];
}

/** Biquad; `f` may be a function of time (seconds) for sweeps. */
function filter(x, type, f, Q = 0.7071) {
  const y = new Float32Array(x.length);
  let k = coeffs(type, typeof f === 'function' ? f(0) : f, Q);
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (let i = 0; i < x.length; i++) {
    if (typeof f === 'function' && i % 32 === 0) k = coeffs(type, f(i / SR), Q);
    const v = k[0] * x[i] + k[1] * x1 + k[2] * x2 - k[3] * y1 - k[4] * y2;
    x2 = x1; x1 = x[i]; y2 = y1; y1 = v; y[i] = v;
  }
  return y;
}

/** Hann-windowed noise burst: the "mallet". Low `lp` = felt, high = spoon or nail. */
function burst(ms, lp, seed, { click = 0, hp = 0 } = {}) {
  const n = Math.max(3, T(ms / 1000));
  let x = noise(n, seed);
  for (let i = 0; i < n; i++) x[i] *= 0.5 - 0.5 * Math.cos((TAU * i) / (n - 1));
  if (lp) x = filter(x, 'lp', lp);
  if (hp) x = filter(x, 'hp', hp);
  x[0] += click;
  return x;
}

function mix(out, src, at = 0, gain = 1) {
  const off = T(at);
  for (let i = 0; i < src.length && off + i < out.length; i++) out[off + i] += src[i] * gain;
}

/** Bank of two-pole resonators driven by an excitation: struck ceramic, glass, wood. */
function modal(out, at, exc, modes, gain = 1) {
  const off = T(at);
  for (const m of modes) {
    if (m.f > SR * 0.45) continue;
    const w = (TAU * m.f) / SR;
    const r = Math.pow(10, -3 / (m.t60 * SR));
    const c1 = 2 * r * Math.cos(w), c2 = -r * r, g = m.a * Math.sin(w) * gain;
    let y1 = 0, y2 = 0;
    const len = Math.min(out.length - off, T(m.t60 * 1.2) + exc.length);
    for (let i = 0; i < len; i++) {
      const y = g * (i < exc.length ? exc[i] : 0) + c1 * y1 + c2 * y2;
      y2 = y1; y1 = y; out[off + i] += y;
    }
  }
}

/** Additive partials with per-partial decay: string harmonics, felt notes, glass tones. */
function tone(out, at, { f, t60 = 1, partials = [[1, 1, 1]], attack = 0.004, B = 0, shimmer = 0, seed = 1, amp = 1 }) {
  const off = T(at);
  const len = Math.min(out.length - off, T(t60 * 1.1));
  const r = mulberry32(seed);
  const add = (fk, a, tau, ph) => {
    for (let i = 0; i < len; i++) {
      const t = i / SR;
      const env = (t < attack ? 0.5 - 0.5 * Math.cos((Math.PI * t) / attack) : 1) * Math.exp(-t / tau);
      out[off + i] += a * env * Math.sin(TAU * fk * t + ph);
    }
  };
  for (const [k, a, dmul = 1] of partials) {
    const fk = f * k * Math.sqrt(1 + B * k * k);
    if (fk > SR * 0.45) continue;
    const tau = (t60 * dmul) / 6.91;
    add(fk, a * amp, tau, r() * TAU);
    // A detuned twin on the fundamental gives a slow, living beat instead of a flat sine.
    if (shimmer && k === 1) add(fk + shimmer, a * amp * 0.22, tau, r() * TAU);
  }
}

/** Karplus–Strong plucked string. `choke` mutes it with a finger at that time. */
function pluck(out, at, { f, t60 = 0.4, s = 0.4, pos = 0.18, excLp = 6000, seed = 1, choke = null, chokeT60 = 0.03, amp = 1 }) {
  const off = T(at);
  const len = Math.min(out.length - off, T(Math.max(t60, 0.05) * 1.2));
  const L = SR / f;
  const N = Math.max(2, Math.round(L));
  let e = filter(noise(N, seed), 'lp', excLp);
  const p = Math.max(1, Math.round(pos * N));
  const exc = new Float32Array(N);
  for (let i = 0; i < N; i++) exc[i] = e[i] - (i >= p ? e[i - p] : 0);
  const y = new Float32Array(len);
  const D = L - s;
  for (let i = 0; i < len; i++) {
    const t = i / SR;
    const muted = choke !== null && t >= choke;
    const loop = Math.pow(10, -3 / ((muted ? chokeT60 : t60) * SR)) ** L;
    const ss = muted ? 0.5 : s;
    const idx = i - D;
    let fb = 0;
    if (idx >= 1) {
      const i0 = Math.floor(idx), fr = idx - i0;
      const a = y[i0] * (1 - fr) + y[i0 + 1 < i ? i0 + 1 : i0] * fr;
      const b = y[i0 - 1] * (1 - fr) + y[i0] * fr;
      fb = loop * ((1 - ss) * a + ss * b);
    }
    y[i] = (i < N ? exc[i] : 0) + fb;
  }
  mix(out, y, at, amp);
}

/** A water bubble: a sine whose pitch rises as it reaches the surface. */
function bubble(out, at, { f, rise = 1.5, dur = 0.04, amp = 1 }) {
  const off = T(at), len = T(dur * 2.5);
  let ph = 0;
  for (let i = 0; i < len && off + i < out.length; i++) {
    const t = i / SR;
    ph += (TAU * f * (1 + (rise - 1) * Math.min(t / dur, 1))) / SR;
    const env = Math.min(t / 0.001, 1) * Math.exp(-t / (dur / 2.5));
    out[off + i] += amp * env * Math.sin(ph);
  }
}

/** Breath: enveloped noise through a (possibly sweeping) band-pass. */
function breath(out, at, { dur, f, Q = 3, attack = 0.02, amp = 1, seed = 1 }) {
  const n = T(dur);
  let x = noise(n, seed);
  x = filter(x, 'bp', f, Q);
  for (let i = 0; i < n; i++) {
    const t = i / SR;
    x[i] *= Math.min(t / attack, 1) * Math.exp(-Math.max(0, t - attack) / (dur / 4));
  }
  mix(out, x, at, amp);
}

// ---------------------------------------------------------------- measurement

// ITU-R BS.1770 K-weighting at 48 kHz.
function kWeight(x) {
  const run = (x, b, a) => {
    const y = new Float32Array(x.length);
    let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
    for (let i = 0; i < x.length; i++) {
      const v = b[0] * x[i] + b[1] * x1 + b[2] * x2 - a[1] * y1 - a[2] * y2;
      x2 = x1; x1 = x[i]; y2 = y1; y1 = v; y[i] = v;
    }
    return y;
  };
  const s1 = run(x, [1.53512485958697, -2.69169618940638, 1.19839281085285], [1, -1.69065929318241, 0.73248077421585]);
  return run(s1, [1, -2, 1], [1, -1.99004745483398, 0.99007225036621]);
}

/** Max K-weighted loudness over a sliding 200 ms window (close to the ear's integration time for short cues). */
function loudness(x, win = 0.2) {
  const W = T(win);
  const padded = new Float32Array(x.length + 2 * W);
  padded.set(x, W);
  const k = kWeight(padded);
  let sum = 0, best = 0;
  for (let i = 0; i < k.length; i++) {
    sum += k[i] * k[i];
    if (i >= W) sum -= k[i - W] * k[i - W];
    if (sum > best) best = sum;
  }
  return -0.691 + 10 * Math.log10(best / W + 1e-12);
}

function fftMag(x) {
  let n = 1; while (n < x.length) n <<= 1;
  const re = new Float64Array(n), im = new Float64Array(n);
  re.set(x);
  for (let i = 1, j = 0; i < n; i++) {
    let bit = n >> 1;
    for (; j & bit; bit >>= 1) j ^= bit;
    j ^= bit;
    if (i < j) { [re[i], re[j]] = [re[j], re[i]]; }
  }
  for (let len = 2; len <= n; len <<= 1) {
    const ang = -TAU / len, wr = Math.cos(ang), wi = Math.sin(ang);
    for (let i = 0; i < n; i += len) {
      let cr = 1, ci = 0;
      for (let j = 0; j < len / 2; j++) {
        const ar = re[i + j + len / 2] * cr - im[i + j + len / 2] * ci;
        const ai = re[i + j + len / 2] * ci + im[i + j + len / 2] * cr;
        re[i + j + len / 2] = re[i + j] - ar; im[i + j + len / 2] = im[i + j] - ai;
        re[i + j] += ar; im[i + j] += ai;
        const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t;
      }
    }
  }
  return { re, im, n };
}

function analyze(x) {
  let peak = 0, last = 0;
  for (let i = 0; i < x.length; i++) peak = Math.max(peak, Math.abs(x[i]));
  for (let i = 0; i < x.length; i++) if (Math.abs(x[i]) > peak * 0.001) last = i; // -60 dB tail
  const { re, im, n } = fftMag(x);
  let e = 0, ef = 0, eHi = 0;
  for (let i = 1; i < n / 2; i++) {
    const p = re[i] * re[i] + im[i] * im[i], f = (i * SR) / n;
    e += p; ef += p * f; if (f >= 700) eHi += p;
  }
  return {
    lufs: +loudness(x).toFixed(1),
    peakDb: +(20 * Math.log10(peak + 1e-12)).toFixed(1),
    ms: Math.round((last / SR) * 1000),
    centroidHz: Math.round(ef / e),
    phoneBand: +(eHi / e).toFixed(2), // share of energy a phone speaker reproduces well (>= 700 Hz)
  };
}

// ---------------------------------------------------------------- rendering helpers

function render(dur, fn) {
  const out = new Float32Array(T(dur));
  fn(out);
  return out;
}

function finish(x, targetLufs) {
  // DC block, then trim the tail at -66 dB and fade the last 4 ms so nothing clicks.
  x = filter(x, 'hp', 30);
  let peak = 0;
  for (const v of x) peak = Math.max(peak, Math.abs(v));
  let last = x.length - 1;
  while (last > 0 && Math.abs(x[last]) < peak * 0.0005) last--;
  x = x.slice(0, Math.min(x.length, last + T(0.004)));
  const fade = Math.min(T(0.004), x.length);
  for (let i = 0; i < fade; i++) x[x.length - 1 - i] *= i / fade;
  if (targetLufs !== undefined) {
    const g = Math.pow(10, (targetLufs - loudness(x)) / 20);
    for (let i = 0; i < x.length; i++) x[i] *= g;
  }
  peak = 0;
  for (const v of x) peak = Math.max(peak, Math.abs(v));
  if (peak > 0.708) { // keep 3 dB of headroom for overlapping cues
    const g = 0.708 / peak;
    for (let i = 0; i < x.length; i++) x[i] *= g;
  }
  return x;
}

function wav(x) {
  const b = Buffer.alloc(44 + x.length * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + x.length * 2, 4); b.write('WAVE', 8);
  b.write('fmt ', 12); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22);
  b.writeUInt32LE(SR, 24); b.writeUInt32LE(SR * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34);
  b.write('data', 36); b.writeUInt32LE(x.length * 2, 40);
  for (let i = 0; i < x.length; i++) b.writeInt16LE(Math.round(Math.max(-1, Math.min(1, x[i])) * 32767), 44 + i * 2);
  return b;
}

// ---------------------------------------------------------------- notes (D major; A5 is the AIscend "done" note)

const N = { D5: 587.33, E5: 659.26, Fs5: 739.99, G5: 783.99, A5: 880, B5: 987.77, D6: 1174.66, E6: 1318.51, Fs6: 1479.98, A6: 1760 };

// ---------------------------------------------------------------- palette: current v1 (port of the old Swift recipes)

function v1(notes, volume, brightness, attack = 0.004) {
  const total = Math.max(...notes.map(([, s, d]) => s + d)) + 0.02;
  return render(total, (out) => {
    const partials = [[1, 1], [2, 0.35 * brightness], [3, 0.18 * brightness], [4.2, 0.08 * brightness]];
    for (const [f, start, dur] of notes) {
      const off = T(start), n = T(dur);
      for (let i = 0; i < n && off + i < out.length; i++) {
        const t = i / SR;
        const env = Math.min(t / attack, 1) * Math.exp((-5.2 * t) / dur);
        let s = 0;
        for (const [ratio, g] of partials) if (g > 0) s += g * Math.exp((-2.5 * (ratio - 1) * t) / dur) * Math.sin(TAU * f * ratio * t);
        out[off + i] += s * env * volume;
      }
    }
  });
}

const V1 = {
  tap: () => v1([[1760, 0, 0.045]], 0.1, 0.25),
  select: () => v1([[1318.5, 0, 0.05]], 0.07, 0.2),
  advance: () => v1([[659.3, 0, 0.09], [987.8, 0.07, 0.14]], 0.12, 0.35),
  type: () => v1([[2093, 0, 0.022]], 0.035, 0.1),
  success: () => v1([[1046.5, 0, 0.22], [1318.5, 0.07, 0.24], [1568, 0.14, 0.42]], 0.13, 0.45),
  reveal: () => v1([[523.3, 0, 0.5], [784, 0.08, 0.5], [1046.5, 0.16, 0.6], [1568, 0.26, 0.5]], 0.1, 0.55, 0.06),
  unlock: () => v1([[784, 0, 0.18], [1174.7, 0.06, 0.2], [1568, 0.12, 0.24], [2349.3, 0.2, 0.5]], 0.12, 0.6),
  warning: () => v1([[587.3, 0, 0.12], [440, 0.1, 0.2]], 0.11, 0.15),
  timerTick: () => v1([[1480, 0, 0.03]], 0.06, 0.15),
  timerPhase: () => v1([[880, 0, 0.55], [1318.5, 0.09, 0.6]], 0.14, 0.5),
  timerDone: () => v1([[1046.5, 0, 0.35], [1318.5, 0.16, 0.35], [1568, 0.32, 0.35], [2093, 0.48, 0.8]], 0.15, 0.55),
  planReady: () => v1([[261.6, 0, 1.3], [523.3, 0, 1.2], [659.3, 0.08, 1.1], [784, 0.16, 1.05], [987.8, 0.24, 0.95], [1046.5, 0.34, 1.25], [1568, 0.5, 0.8]], 0.1, 0.22, 0.04),
};

// ---------------------------------------------------------------- palette: Ceramic & String

/** Dry teacup-rim tick: a spoon touching glazed ceramic. Cup modes split into a beating doublet. */
function cupTick(out, at, { f0 = 2350, seed = 1, amp = 1, dry = 1 }) {
  const exc = burst(0.5, 9000, seed, { click: 0.6, hp: 800 });
  modal(out, at, exc, [
    { f: f0, a: 1, t60: 0.1 * dry }, { f: f0 * 1.0065, a: 0.55, t60: 0.1 * dry },
    { f: f0 * 2.61, a: 0.42, t60: 0.065 * dry }, { f: f0 * 4.72, a: 0.22, t60: 0.04 * dry }, { f: f0 * 7.2, a: 0.1, t60: 0.025 * dry },
  ], amp);
}

/** Muted string harmonic: a near-pure note with a soft pluck at the front. */
function harmonic(out, at, f, { t60 = 1, amp = 1, seed = 1, attack = 0.003, shimmer = 0.7 } = {}) {
  tone(out, at, { f, t60, attack, B: 0.00015, shimmer, seed, amp, partials: [[1, 1, 1], [2, 0.22, 0.55], [3, 0.09, 0.35], [4, 0.035, 0.25]] });
  pluck(out, at, { f, t60: 0.07, s: 0.3, excLp: 5000, amp: 0.25 * amp, seed: seed + 100 });
}

/** Ceramic set down on felt: a cushioned knock with a muted low string under it. */
function knock(out, at, { j = 1, seed = 1, amp = 1 }) {
  modal(out, at, burst(5, 3200, seed), [
    { f: 760 * j, a: 1, t60: 0.11 }, { f: 760 * j * 2.68, a: 0.6, t60: 0.06 },
    { f: 760 * j * 5.05, a: 0.25, t60: 0.035 }, { f: 2400 * j, a: 0.5, t60: 0.06 },
  ], amp);
}

const CS = {
  tap: [1, 1.018, 0.986, 1.031].map((j, v) => () => render(0.16, (o) => {
    cupTick(o, 0, { f0: 2350 * j, seed: 11 + v });
    mix(o, burst(1.5, 6000, 51 + v), 0, 0.02);
  })),
  select: [0, 6, -5, 3].map((c, v) => () => render(0.32, (o) => {
    pluck(o, 0, { f: N.D6 * cents(c), t60: 0.22, s: 0.35, pos: 0.2 + 0.03 * v, excLp: 7000, seed: 41 + v });
    cupTick(o, 0, { f0: 2900, seed: 61 + v, amp: 0.12 });
  })),
  undo: [1, 0.985, 1.012].map((j, v) => () => render(0.26, (o) => {
    knock(o, 0, { j, seed: 21 + v, amp: 1 });
    pluck(o, 0.004, { f: N.Fs5 * j, t60: 0.12, s: 0.45, excLp: 4000, amp: 0.5, seed: 31 + v });
  })),
  advance: [0, 1].map((v) => () => render(0.55, (o) => {
    pluck(o, 0, { f: N.D5, t60: 0.25, s: 0.4, excLp: 6000, amp: 0.7, seed: 71 + v });
    pluck(o, 0.045, { f: N.A5, t60: 0.35, s: 0.35, excLp: 7000, seed: 81 + v });
  })),
  success: [0, 1].map((v) => () => render(1.15, (o) => {
    cupTick(o, 0, { f0: 2350, seed: 91 + v, amp: 0.15 });
    harmonic(o, 0.002, N.A5, { t60: 1.0, seed: 3 + v, shimmer: 0.6 + 0.2 * v });
  })),
  resolve: [0].map(() => () => render(1.25, (o) => {
    harmonic(o, 0, N.B5, { t60: 0.2, amp: 0.45, seed: 7 });
    harmonic(o, 0.075, N.A5, { t60: 1.0, seed: 3 });
  })),
  blocked: [0, 1].map((v) => () => render(0.22, (o) => {
    pluck(o, 0, { f: N.B5 * cents(v ? -4 : 0), t60: 0.5, s: 0.4, excLp: 6000, choke: 0.055, chokeT60: 0.02, seed: 101 + v });
    mix(o, burst(3, 900, 111 + v), 0.055, 0.25);
    knock(o, 0.05, { j: 1, seed: 121 + v, amp: 0.3 });
  })),
  milestone: [0].map(() => () => render(1.95, (o) => {
    harmonic(o, 0, N.A5, { t60: 1.6, seed: 3 });
    harmonic(o, 0.09, N.D5, { t60: 1.5, amp: 0.8, seed: 13 });
    harmonic(o, 0.15, N.Fs5, { t60: 1.4, amp: 0.7, seed: 17 });
    harmonic(o, 0.22, N.E6, { t60: 1.3, amp: 0.55, seed: 19 });
  })),
  unlock: [0].map(() => () => render(2.05, (o) => {
    harmonic(o, 0, N.A5, { t60: 1.6, seed: 3 });
    harmonic(o, 0.09, N.D5, { t60: 1.5, amp: 0.8, seed: 13 });
    harmonic(o, 0.15, N.Fs5, { t60: 1.4, amp: 0.7, seed: 17 });
    harmonic(o, 0.22, N.E6, { t60: 1.3, amp: 0.55, seed: 19 });
    harmonic(o, 0.32, N.A6, { t60: 1.0, amp: 0.4, seed: 23 });
  })),
  planReady: [0].map(() => () => render(2.45, (o) => {
    const notes = [[N.A5, 0, 1], [N.D5, 0.14, 0.8], [N.Fs5, 0.26, 0.7], [N.E6, 0.38, 0.55], [N.A6, 0.52, 0.35]];
    notes.forEach(([f, at, amp], i) => harmonic(o, at, f, { t60: 1.8, amp, attack: 0.02, seed: 29 + i }));
  })),
  reveal: [0].map(() => () => render(1.75, (o) => {
    [[N.D5, 0, 0.8], [N.A5, 0.08, 1], [N.D6, 0.16, 0.7], [N.E6, 0.26, 0.5]]
      .forEach(([f, at, amp], i) => harmonic(o, at, f, { t60: 1.3, amp, attack: 0.012, seed: 37 + i }));
  })),
  type: [0, 1, 2, 3].map((v) => () => render(0.05, (o) => cupTick(o, 0, { f0: 3300 * (0.94 + 0.04 * v), seed: 131 + v, dry: 0.25 }))),
  // AIscend-specific: Cendi's babble while his lines type. A soft voiced "bah" (warm harmonics
  // through two vowel formants, pitch falling a little), 6 pitches so a line sounds like speech.
  cendiTalk: [392, 440, 415, 466, 370, 494].map((f0, v) => () => render(0.11, (o) => {
    const n = T(0.09), formants = [[820 + 60 * v, 5, 1], [1250 + 90 * (v % 3), 6, 0.55]];
    const x = new Float32Array(n);
    let ph = 0;
    for (let i = 0; i < n; i++) {
      const t = i / SR;
      ph += (TAU * f0 * (1.06 - 0.1 * Math.min(t / 0.07, 1))) / SR;
      let s = 0;
      for (let k = 1; k <= 8; k++) s += Math.sin(k * ph) / k;
      x[i] = s * Math.min(t / 0.006, 1) * Math.exp(-t / 0.028);
    }
    for (const [f, Q, a] of formants) mix(o, filter(x, 'bp', f, Q), 0, a);
    mix(o, x, 0, 0.12);
  })),
  // Played in order, never shuffled: tick, tock, tick, tock — a quiet ceramic clock.
  timerTick: [2650, 2080].map((f0, v) => () => render(0.08, (o) => cupTick(o, 0, { f0, seed: 141 + v, dry: 0.45 }))),
  timerPhase: [0].map(() => () => render(1.1, (o) => {
    harmonic(o, 0, N.A5, { t60: 0.9, seed: 43 });
    harmonic(o, 0.06, N.E6, { t60: 0.9, amp: 0.7, seed: 47 });
  })),
  timerDone: [0].map(() => () => render(2.3, (o) => {
    // A felt mallet on a ceramic bowl; the split fundamental makes the bowl wobble.
    modal(o, 0, burst(6, 2000, 151), [
      { f: N.A5, a: 1, t60: 2.0 }, { f: N.A5 + 2.6, a: 0.7, t60: 2.0 },
      { f: N.A5 * 2.74, a: 0.35, t60: 0.9 }, { f: N.A5 * 5.3, a: 0.12, t60: 0.4 },
    ]);
    harmonic(o, 0.12, N.E6, { t60: 1.4, amp: 0.4, seed: 53 });
  })),
  // AIscend-specific: a ceramic bead slides up the string as the streak grows.
  streak: [0].map(() => () => render(1.05, (o) => {
    cupTick(o, 0, { f0: 3800, seed: 161, dry: 0.3, amp: 0.6 });
    harmonic(o, 0.01, N.A5, { t60: 0.5, amp: 0.7, seed: 59 });
    harmonic(o, 0.07, N.E6, { t60: 0.55, amp: 0.7, seed: 61 });
    harmonic(o, 0.13, N.A6, { t60: 0.8, amp: 0.6, seed: 67 });
  })),
  // AIscend-specific: water into a ceramic cup. Pitch climbs D, E, F#, G as the bottle fills;
  // the target itself lands on A, the "done" note.
  pour: [N.D5, N.E5, N.Fs5, N.G5].map((rung, v) => () => render(0.42, (o) => {
    bubble(o, 0, { f: rung * 1.5, rise: 1.45, dur: 0.035 });
    bubble(o, 0.05, { f: rung * 2.1, rise: 1.35, dur: 0.025, amp: 0.5 });
    modal(o, 0.01, burst(1.5, 6000, 171 + v, { click: 0.3 }), [{ f: rung, a: 0.6, t60: 0.25 }, { f: rung * 2.7, a: 0.25, t60: 0.1 }], 0.5);
  })),
  // AIscend-specific: a face photo captured. Two ceramic ticks like a shutter, then a quiet D6.
  capture: [0].map(() => () => render(0.62, (o) => {
    cupTick(o, 0, { f0: 2600, seed: 181, dry: 0.6 });
    cupTick(o, 0.028, { f0: 2350, seed: 182, dry: 0.6, amp: 0.8 });
    harmonic(o, 0.03, N.D6, { t60: 0.5, amp: 0.3, seed: 71 });
  })),
};

// ---------------------------------------------------------------- palette: Paper & Felt

const PF = {
  tap: [0, 1, 2, 3].map((v) => () => render(0.09, (o) => {
    let flick = burst(3, 0, 201 + v, { click: 0.4 });
    flick = filter(filter(flick, 'bp', 3500 * (1 + 0.05 * v), 0.8), 'hp', 1500);
    mix(o, flick, 0, 1);
    modal(o, 0, burst(1, 5000, 211 + v), [{ f: 950 * (1 + 0.03 * v), a: 1, t60: 0.025 }, { f: 2100, a: 0.6, t60: 0.02 }], 0.3);
  })),
  undo: [0, 1, 2].map((v) => () => render(0.2, (o) => {
    modal(o, 0, burst(5, 2800, 221 + v), [{ f: 780 * (1 + 0.02 * v), a: 1, t60: 0.08 }, { f: 780 * 2.9, a: 0.5, t60: 0.04 }, { f: 780 * 5.6, a: 0.2, t60: 0.02 }]);
    breath(o, 0, { dur: 0.04, f: 2500, Q: 0.7, attack: 0.005, amp: 0.02, seed: 231 + v });
  })),
  success: [0, 1].map((v) => () => render(1.05, (o) => {
    // Felt hammer on a piano string: soft attack, upper partials fall away fast.
    tone(o, 0, { f: N.A5, t60: 0.9, attack: 0.007, B: 0.0004, seed: 241 + v, shimmer: 0.5,
      partials: [1, 2, 3, 4, 5, 6].map((k) => [k, 1 / Math.pow(k, 1.6), 1 / k]) });
    mix(o, filter(burst(5, 600, 251 + v), 'lp', 600), 0, 0.6);
  })),
};

// ---------------------------------------------------------------- palette: Glass & Air

const GA = {
  tap: [0, 1, 2, 3].map((v) => () => render(0.22, (o) => {
    const f0 = 3100 * (1 + 0.02 * (v - 1.5));
    modal(o, 0, burst(0.4, 0, 301 + v, { click: 0.5, hp: 1000 }), [
      { f: f0, a: 1, t60: 0.18 }, { f: f0 * 2.32, a: 0.5, t60: 0.1 }, { f: f0 * 4.25, a: 0.3, t60: 0.06 }, { f: f0 * 6.63, a: 0.15, t60: 0.04 },
    ]);
    breath(o, 0, { dur: 0.03, f: 7000, Q: 1.5, attack: 0.002, amp: 0.03, seed: 311 + v });
  })),
  undo: [0, 1, 2].map((v) => () => render(0.26, (o) => {
    const n = T(0.18);
    let x = filter(noise(n, 321 + v), 'bp', (t) => 2600 - 1300 * Math.min(t / 0.12, 1), 3);
    for (let i = 0; i < n; i++) { const t = i / SR; x[i] *= Math.min(t / 0.015, 1) * Math.exp(-t / 0.05); }
    mix(o, x, 0, 0.5);
    modal(o, 0, burst(3, 3000, 331 + v), [{ f: 990, a: 1, t60: 0.12 }, { f: 990 * 2.32, a: 0.4, t60: 0.06 }], 0.3);
  })),
  success: [0, 1].map((v) => () => render(1.3, (o) => {
    tone(o, 0, { f: N.A5, t60: 1.2, attack: 0.018, seed: 341 + v, shimmer: 0.8, partials: [[1, 1, 1], [2, 0.08, 0.5], [2.76, 0.05, 0.4]] });
    breath(o, 0, { dur: 0.3, f: N.A5, Q: 6, attack: 0.025, amp: 0.25, seed: 351 + v });
    breath(o, 0, { dur: 0.2, f: N.A6, Q: 4, attack: 0.02, amp: 0.1, seed: 361 + v });
  })),
};

// ---------------------------------------------------------------- cue map (shipped palette)

// Loudness is relative to the completion note (dB). Priority decides which cue survives
// when one gesture fires several within 120 ms: only a strictly higher priority interrupts.
// Keep `priority` and `order` in sync with AIscendSound.swift.
const CUE_MAP = {
  type:       { sound: 'Ceramic grain, 4 pitches', rel: -17, priority: 0, order: 'shuffle', trigger: 'Typed copy, per character (onboarding, Cendi lines)' },
  cendiTalk:  { sound: 'Soft voiced blip through two vowel formants, 6 pitches', rel: -15, priority: 0, order: 'shuffle', trigger: 'Cendi speech bubbles, every other typed letter' },
  timerTick:  { sound: 'Dry rim tick then a lower tock, alternating', rel: -13, priority: 0, order: 'sequence', trigger: 'Skin care / step timers, last seconds (tick-tock)' },
  tap:        { sound: 'Spoon on a teacup rim, 4 slightly different cups', rel: -11, priority: 1, order: 'shuffle', trigger: 'Haptics lightTap / softImpact: buttons, cards, small adds' },
  select:     { sound: 'Short muted pluck on D6 (pick up), 4 takes', rel: -11, priority: 2, order: 'shuffle', trigger: 'Haptics selection: picking a chip, tab, option (pick-up pluck)' },
  undo:       { sound: 'Cup set down on felt with a muted F#5 underneath (put down)', rel: -10, priority: 3, order: 'shuffle', trigger: 'Unchecking a routine step, removing water (put-down knock)' },
  advance:    { sound: 'Two quick plucks rising D5 to A5', rel: -8,  priority: 3, order: 'shuffle', trigger: 'Haptics mediumImpact: Continue, next step (D to A)' },
  capture:    { sound: 'Two ceramic ticks like a shutter, then a quiet D6 harmonic', rel: -6,  priority: 4, order: 'shuffle', trigger: 'Face scan: front or side photo captured' },
  pour:       { sound: 'Bubbles into a ceramic cup; D, E, F#, G as the bottle fills', rel: -7,  priority: 4, order: 'indexed', trigger: 'Water logged below target; rung follows how full the bottle is' },
  blocked:    { sound: 'B5 pluck choked by a finger after 55 ms', rel: -6,  priority: 5, order: 'shuffle', trigger: 'Haptics warning / error: no face, failed save, invalid input (damped B)' },
  timerPhase: { sound: 'Open fifth, A5 + E6 harmonics', rel: -2,  priority: 5, order: 'shuffle', trigger: 'Timer moves to its next phase' },
  success:    { sound: 'One muted string harmonic on A5', rel: 0,   priority: 6, order: 'shuffle', trigger: 'Haptics success: step done, saved, scan finished (one A)' },
  resolve:    { sound: 'B5 grace note resolving to the A5 harmonic', rel: 0,   priority: 6, order: 'shuffle', trigger: 'Automatic: a success within 8 s of a blocked cue (B resolves to A)' },
  reveal:     { sound: 'Harmonics rolling up D5, A5, D6, E6', rel: -3,  priority: 6, order: 'shuffle', trigger: 'A result or score appears, launch scan pass' },
  streak:     { sound: 'Ceramic bead click, then A5, E6, A6 rising', rel: 1,   priority: 7, order: 'shuffle', trigger: 'Streak milestone (A, E, A rising)' },
  timerDone:  { sound: 'Felt mallet on a ceramic bowl tuned to A, with a soft E6', rel: 1,   priority: 7, order: 'shuffle', trigger: 'Timer finished (ceramic bowl)' },
  milestone:  { sound: 'The A5 note opens into D add9 (D5 F#5 A5 E6)', rel: 2,   priority: 8, order: 'shuffle', trigger: 'Whole routine complete (A opens into D add9)' },
  unlock:     { sound: 'Milestone chord with an A6 on top', rel: 2,   priority: 8, order: 'shuffle', trigger: 'Premium unlocked, big post-scan moments' },
  planReady:  { sound: 'Milestone chord, slower bloom, A6 on top', rel: 1,   priority: 8, order: 'shuffle', trigger: 'Onboarding plan finished tuning (slow D add9 bloom)' },
};

// ---------------------------------------------------------------- build

const ANCHOR = Math.round(loudness(V1.success())); // new "done" note sits at today's success level
const COMPARE = { tap: ANCHOR - 11, undo: ANCHOR - 10, success: ANCHOR };

const out = { anchorLufs: ANCHOR, sampleRate: SR, palettes: {}, cueMap: {} };
const bundle = {};
const playgroundDir = path.join(ROOT, 'Docs/SoundPlayground');
const shippedDir = path.join(ROOT, 'AIscend/Resources/Sounds');
fs.rmSync(path.join(playgroundDir, 'wav'), { recursive: true, force: true });
fs.rmSync(shippedDir, { recursive: true, force: true });
fs.mkdirSync(shippedDir, { recursive: true });

function emit(paletteId, cue, renders, target) {
  const dir = path.join(playgroundDir, 'wav', paletteId);
  fs.mkdirSync(dir, { recursive: true });
  const files = renders.map((fn, i) => {
    const x = finish(fn(), target);
    const name = `${cue}_${i + 1}`;
    const data = wav(x);
    fs.writeFileSync(path.join(dir, `${name}.wav`), data);
    if (paletteId === 'cs') fs.writeFileSync(path.join(shippedDir, `aiscend_${cue}_${i + 1}.wav`), data);
    bundle[`${paletteId}/${name}`] = data.toString('base64');
    return { file: `${paletteId}/${name}`, ...analyze(x) };
  });
  (out.palettes[paletteId] ??= {})[cue] = files;
}

// Today's palette at its native level; undo and milestone are what the app actually plays for them.
for (const [cue, fn] of Object.entries(V1)) emit('v1', cue, [fn]);
emit('v1', 'undo', [V1.select]);
emit('v1', 'milestone', [V1.unlock]);
emit('v1', 'blocked', [V1.warning]);
for (const [id, pal] of [['pf', PF], ['ga', GA]]) for (const cue of Object.keys(COMPARE)) emit(id, cue, pal[cue], COMPARE[cue]);
for (const [cue, meta] of Object.entries(CUE_MAP)) {
  emit('cs', cue, CS[cue], ANCHOR + meta.rel);
  out.cueMap[cue] = meta;
}

fs.writeFileSync(path.join(playgroundDir, 'sounds.js'),
  `// Generated by scripts/sound/generate-sounds.mjs. Do not edit.\nwindow.AISCEND_SOUND_MANIFEST = ${JSON.stringify(out)};\nwindow.AISCEND_SOUND_DATA = ${JSON.stringify(bundle)};\n`);

// Cue map markdown.
const rows = Object.entries(CUE_MAP).map(([cue, m]) => {
  const f = out.palettes.cs[cue];
  const ms = Math.max(...f.map((x) => x.ms));
  return `| \`${cue}\` | ${m.trigger} | ${m.sound} | ${ms} ms | ${f[0].lufs} LUFS (${m.rel >= 0 ? '+' : ''}${m.rel} dB) | ${m.priority} | ${f.length}${m.order === 'sequence' ? ' (tick/tock)' : m.order === 'indexed' ? ' (by fill)' : ''} |`;
});
fs.writeFileSync(path.join(playgroundDir, 'cue-map.md'), `# AIscend cue map (Ceramic & String)

Generated by \`scripts/sound/generate-sounds.mjs\`. Level is the loudest 200 ms window, K-weighted, at full app volume
before the system volume. dB in brackets is relative to the completion note, which is matched to the old success cue (${ANCHOR} LUFS).
Within 120 ms only a strictly higher priority cue is heard. Repeats of one cue inside 350 ms drop 1 dB each (floor -6 dB).

| Cue | Trigger | Sound | Duration | Level | Priority | Variants |
|---|---|---|---|---|---|---|
${rows.join('\n')}
`);

// Console report.
console.log(`anchor ${ANCHOR} LUFS`);
for (const [pid, cues] of Object.entries(out.palettes)) {
  for (const [cue, files] of Object.entries(cues)) {
    const f = files[0];
    console.log(`${pid.padEnd(3)} ${cue.padEnd(11)} x${files.length} ${String(f.lufs).padStart(6)} LUFS  peak ${String(f.peakDb).padStart(6)}  ${String(f.ms).padStart(5)} ms  centroid ${String(f.centroidHz).padStart(5)}  phone ${f.phoneBand}`);
  }
}
