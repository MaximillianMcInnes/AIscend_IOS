# VoiceMaxxing pitch analysis

## Algorithm

VoiceMaxxing uses a native YIN fundamental-frequency detector. It does not select the largest FFT bin. YIN measures periodicity in the time domain with a cumulative mean-normalized difference function, which makes it less likely to report a strong harmonic as the fundamental.

Before analysis, input channels are averaged to mono. A short box-filter decimator reduces typical 44.1 kHz recordings to approximately 8.82 kHz while attenuating high-frequency content. The global DC offset is removed, then one gain value is applied to the entire sample. Gain is capped at 4× and below digital full scale, preserving relative dynamics between frames.

## Default parameters

| Parameter | Value |
| --- | --- |
| Analysis sample rate | Approximately 8–8.82 kHz |
| Frame size | 50 ms |
| Hop size | 10 ms, giving 80% overlap |
| Search range | 65–400 Hz |
| YIN absolute threshold | 0.18 |
| Minimum voiced-frame YIN confidence | 0.72 |
| Minimum authoritative result confidence | 0.42 |
| Comfortable range | 10th–90th percentile |
| Semitone reference | A4 = 440 Hz |

`semitones = 12 × log2(frequency / 440)`

## Frame validation

1. Frames below an adaptive RMS threshold are unvoiced.
2. YIN searches only the configured period range.
3. A fallback candidate must have cumulative normalized difference below 0.30.
4. When a dominant second harmonic produces a plausible half-period, the longer period is selected only when its normalized correlation is materially stronger. Equal repeated periods retain the first fundamental period.
5. Frequencies outside 65–400 Hz are rejected.

## Contour cleanup

- Octave correction compares each reliable frame with the rolling median of the previous five voiced frames. A ±1-octave replacement is accepted only when it reduces a jump greater than eight semitones to less than six semitones.
- A five-frame local median rejects isolated points more than 7.5 semitones from their neighborhood.
- A three-frame median followed by exponential smoothing with α = 0.45 reduces jitter. Smoothing resets across unvoiced gaps so it does not bridge pauses. This preserves continuous glides while suppressing single-frame errors.

## Summary and confidence

- Average pitch is a 10% trimmed mean.
- Median pitch is the 50th percentile.
- Comfortable boundaries are P10 and P90.
- Observed extremes are the minimum and maximum remaining reliable frames and are never described as the user's normal low or high voice.
- Total observed range and comfortable range are reported separately.

Overall confidence combines voiced-frame coverage, estimated signal-to-noise ratio, average YIN confidence, frame-to-frame tracking consistency, recording duration, clipping, and silence percentage. Below 0.42, summary values are withheld and the UI asks for a quieter retake at a comfortable volume.

## Expected accuracy

For clean, sustained synthetic tones from 80–300 Hz, automated tests require the median and trimmed mean to be within the greater of 2 Hz or 2.5% of the generated fundamental. Real speech varies more because of consonants, breath noise, microphones, rooms, and natural pitch movement; the confidence gate and robust percentiles are therefore part of the measurement, not merely presentation.

