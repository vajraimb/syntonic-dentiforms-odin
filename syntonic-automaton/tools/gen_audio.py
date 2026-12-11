#!/usr/bin/env python3
"""Generate a 30 s dark-ambient soundtrack for Syntonic Automaton."""
import math, os, struct, wave
import numpy as np

SR = 48000
DUR = 30.0
N = int(SR * DUR)
t = np.arange(N, dtype=np.float64) / SR

rng = np.random.default_rng(20261211)

def env_ad(n, attack, decay, curve=4.0):
    a = np.linspace(0, 1, max(1, int(attack * SR)), endpoint=False)
    d = np.exp(-np.linspace(0, curve, max(1, n - len(a))))
    e = np.concatenate([a, d])
    if len(e) < n:
        e = np.pad(e, (0, n - len(e)))
    return e[:n]

def onepole_lp(x, cutoff):
    a = math.exp(-2 * math.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y

def onepole_hp(x, cutoff):
    return x - onepole_lp(x, cutoff)

# ---------------------------------------------------------------- drone ----
drone = np.zeros(N)
for f, amp in [(55.0, 0.30), (82.5, 0.18), (110.0, 0.10), (165.0, 0.05)]:
    # slow beating detune
    drone += amp * np.sin(2 * np.pi * (f + 0.03 * np.sin(2 * np.pi * 0.05 * t)) * t)
    drone += amp * 0.6 * np.sin(2 * np.pi * (f * 1.003) * t + 0.7)
# breath
lfo = 0.65 + 0.35 * np.sin(2 * np.pi * 0.07 * t + 0.4)
drone *= lfo
# low noise bed
noise = rng.normal(0, 1, N)
bed = onepole_lp(noise, 180.0)
bed = bed / (np.max(np.abs(bed)) + 1e-9) * 0.08
drone += bed
# fade in/out
fade_in = np.clip(t / 2.6, 0, 1) ** 2
fade_out = np.clip((30.0 - t) / 2.6, 0, 1) ** 1.5
drone *= fade_in * fade_out

# ---------------------------------------------------------------- cuts -----
cuts = [2.6, 7.2, 10.8, 14.2, 17.8, 21.2, 22.0, 22.8, 23.6, 24.4, 27.4]
low = np.zeros(N)
click = np.zeros(N)
for c in cuts:
    n0 = int(c * SR)
    n = int(0.9 * SR)
    if n0 >= N: continue
    n = min(n, N - n0)
    tt = np.arange(n) / SR
    # low thump
    f = 48.0 - 18.0 * (tt / max(tt[-1], 1e-6))
    e = np.exp(-tt * 5.0)
    low[n0:n0+n] += 0.55 * np.sin(2 * np.pi * f * tt) * e
    # soft click
    m = min(int(0.06 * SR), N - n0)
    ct = np.arange(m) / SR
    click[n0:n0+m] += 0.25 * rng.normal(0, 1, m) * np.exp(-ct * 60.0)

# metallic ticks at the montage cuts
ticks = np.zeros(N)
for c in [22.0, 22.8, 23.6]:
    n0 = int(c * SR)
    m = min(int(0.35 * SR), N - n0)
    tt = np.arange(m) / SR
    ping = 0.18 * np.sin(2 * np.pi * 1450 * tt) * np.exp(-tt * 18.0)
    ping += 0.10 * np.sin(2 * np.pi * 2170 * tt) * np.exp(-tt * 26.0)
    ticks[n0:n0+m] += ping
    k = min(int(0.025 * SR), N - n0)
    ticks[n0:n0+k] += 0.35 * rng.normal(0, 1, k) * np.exp(-np.arange(k) / SR * 120.0)

# ---------------------------------------------------------------- riser ----
riser = np.zeros(N)
r0, r1 = int(24.4 * SR), int(27.4 * SR)
n = r1 - r0
tt = np.arange(n) / SR
u = tt / (n / SR)
# rising filtered noise
rn = rng.normal(0, 1, n)
# simple time-varying one-pole high-pass: approximate with two bands
band = onepole_hp(rn, 300.0)
band2 = onepole_hp(rn, 1200.0)
riser[r0:r1] = (band * (0.5 + 0.5 * u) + band2 * u * 1.2) * (u ** 2.2) * 0.55
# a rising sine
riser[r0:r1] += 0.12 * np.sin(2 * np.pi * (180 + 900 * u ** 2) * tt) * (u ** 1.6)

# ---------------------------------------------------------------- impact ---
impact = np.zeros(N)
i0 = int(27.4 * SR)
n = min(int(2.2 * SR), N - i0)
tt = np.arange(n) / SR
impact[i0:i0+n] = 0.95 * np.sin(2 * np.pi * 34 * tt) * np.exp(-tt * 1.8)
impact[i0:i0+n] += 0.55 * np.sin(2 * np.pi * 51 * tt) * np.exp(-tt * 3.2)
m = min(int(0.25 * SR), N - i0)
impact[i0:i0+m] += 0.5 * rng.normal(0, 1, m) * np.exp(-np.arange(m) / SR * 30.0)

# ---------------------------------------------------------------- mix ------
mono = drone + low + click + ticks + riser + impact
# gentle high-pass to remove DC
mono = onepole_hp(mono, 25.0)
# normalize
peak = np.max(np.abs(mono))
mono = mono / peak * 0.85

# stereo: slight width via delayed, detuned copy
left = mono.copy()
right = np.roll(mono, int(0.004 * SR)) * 0.96
# widen the drone a little
left += 0.03 * np.roll(bed, 0)
right += 0.03 * np.roll(bed, int(0.007 * SR))
# safety
peak = max(np.max(np.abs(left)), np.max(np.abs(right)))
if peak > 0.98:
    left /= peak / 0.98
    right /= peak / 0.98

stereo = np.stack([left, right], axis=1)
pcm = np.clip(stereo * 32767.0, -32768, 32767).astype('<i2')

out = os.path.join(os.path.dirname(__file__), '..', 'data', 'audio', 'soundtrack.wav')
os.makedirs(os.path.dirname(out), exist_ok=True)
with wave.open(out, 'wb') as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
print(f'wrote {out}  {DUR:.1f}s  peak {peak:.3f}')
