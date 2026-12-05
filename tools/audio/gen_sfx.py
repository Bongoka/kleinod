"""Erzeugt alle Soundeffekte und die Musik prozedural (Synthese mit numpy, keine Fremd-Samples).

Aufruf (Python aus ComfyUI, dort ist numpy dabei):
  "G:/Godot/Comfy Desktop Output/ComfyUI/standalone-env/python.exe" -I tools/audio/gen_sfx.py
Ausgabe: assets/sfx/*.wav (44.1 kHz, 16 bit, mono). Loops sind nahtlos (periodisch erzeugt).
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "sfx")
rng = np.random.default_rng(7)


def t_axis(dur):
    return np.arange(int(SR * dur)) / SR


def env(n, a=0.005, d=0.2, curve=4.0):
    """Attack linear, dann exponentieller Abfall über die Länge."""
    t = np.arange(n) / SR
    e = np.minimum(1.0, t / max(a, 1e-4))
    e *= np.exp(-curve * np.maximum(0, t - a) / max(d, 1e-4))
    return e


def band_noise(n, lo, hi, periodic=True):
    """Bandpass-Rauschen per FFT. periodic=True ergibt einen nahtlosen Loop."""
    x = rng.standard_normal(n)
    f = np.fft.rfft(x)
    fr = np.fft.rfftfreq(n, 1 / SR)
    mask = np.exp(-0.5 * ((np.log(np.maximum(fr, 1)) - np.log(np.sqrt(lo * hi))) / (0.5 * np.log(hi / lo) + 1e-6)) ** 2)
    y = np.fft.irfft(f * mask, n)
    return y / (np.abs(y).max() + 1e-9)


def sine(freq, t, phase=0.0):
    return np.sin(2 * np.pi * freq * t + phase)


def bell(freq, dur, decay=1.0, partials=((1, 1.0), (2.0, 0.5), (3.01, 0.28), (4.2, 0.18), (5.43, 0.1))):
    t = t_axis(dur)
    y = np.zeros_like(t)
    for k, (m, a) in enumerate(partials):
        y += a * sine(freq * m, t) * np.exp(-t * (2.5 + k * 1.6) / decay)
    return y * np.minimum(1, t / 0.002)


def pluck(freq, dur, bright=0.5):
    t = t_axis(dur)
    y = sine(freq, t) + bright * 0.5 * sine(freq * 2, t) + bright * 0.25 * sine(freq * 3, t)
    return y * env(len(t), 0.003, dur * 0.35)


def mix(*parts):
    n = max(len(p[0]) + int(p[1] * SR) for p in parts)
    y = np.zeros(n)
    for arr, off, *g in parts:
        o = int(off * SR)
        y[o:o + len(arr)] += arr * (g[0] if g else 1.0)
    return y


def save(name, y, peak=0.85, fade_out=True):
    y = np.asarray(y, dtype=np.float64)
    if fade_out:
        k = min(len(y), int(0.01 * SR))
        y[-k:] *= np.linspace(1, 0, k)
    y = y / (np.abs(y).max() + 1e-9) * peak
    data = (y * 32767).astype(np.int16)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def note(n):  # MIDI -> Hz
    return 440.0 * 2 ** ((n - 69) / 12)


def main():
    # --- Schleifen ---------------------------------------------------------
    n = SR * 2
    t = np.arange(n) / SR
    grit = band_noise(n, 1800, 6500)
    rasp = band_noise(n, 300, 1200)
    am = 0.75 + 0.25 * np.sin(2 * np.pi * 23 * t)  # 23 Hz = ganzzahlig in 2 s
    whine = 0.18 * sine(880, t) + 0.08 * sine(1320, t)
    save("grind_loop", (grit * 0.7 + rasp * 0.5) * am + whine, 0.8, fade_out=False)
    hum = 0.6 * sine(110, t) + 0.3 * sine(220, t) + 0.15 * sine(330, t) + 0.25 * band_noise(n, 80, 400)
    save("wheel_hum", hum * (0.85 + 0.15 * np.sin(2 * np.pi * 4 * t)), 0.6, fade_out=False)
    tt = t_axis(0.03)
    save("tick", band_noise(len(tt), 2500, 7000, False) * env(len(tt), 0.0005, 0.006), 0.6)
    tt = t_axis(0.06)
    save("beep", sine(1760, tt) * env(len(tt), 0.002, 0.03), 0.5)
    save("perfect", mix((bell(note(84), 1.6), 0), (bell(note(91), 1.4), 0.07, 0.8), (bell(note(96), 1.2), 0.14, 0.5)), 0.8)
    save("good", bell(note(79), 1.0, 0.8), 0.6)
    tt = t_axis(0.5)
    thump = sine(70, tt) * np.exp(-tt * 12)
    crk = band_noise(len(tt), 1500, 9000, False) * np.exp(-tt * 30) * (rng.random(len(tt)) > 0.6)
    save("crack", thump * 0.9 + crk * 1.2, 0.85)
    # --- UI ------------------------------------------------------------------
    tt = t_axis(0.05)
    save("click", sine(1300, tt) * env(len(tt), 0.001, 0.015) + 0.4 * band_noise(len(tt), 2000, 6000, False) * env(len(tt), 0.0005, 0.004), 0.5)
    tt = t_axis(0.04)
    save("hover", sine(2100, tt) * env(len(tt), 0.002, 0.012), 0.25)
    tt = t_axis(0.45)
    sweep = band_noise(len(tt), 400, 4000, False) * np.sin(np.pi * np.minimum(1, tt / 0.45)) ** 2
    save("whoosh", sweep, 0.45)
    tt = t_axis(0.02)
    save("count", sine(2600, tt) * env(len(tt), 0.001, 0.006), 0.3)
    tt = t_axis(0.5)
    stamp = sine(55, tt) * np.exp(-tt * 14) + 0.6 * band_noise(len(tt), 200, 2500, False) * np.exp(-tt * 25)
    save("stamp", stamp, 0.9)
    tt = t_axis(1.3)
    rise = band_noise(len(tt), 500, 5000, False) * (tt / 1.3) ** 2 + 0.4 * sine(220 + 440 * (tt / 1.3) ** 2, tt) * (tt / 1.3)
    save("reveal", rise, 0.6)
    # --- Welt ----------------------------------------------------------------
    save("collect", mix((pluck(note(84), 0.3), 0), (pluck(note(88), 0.3), 0.06), (pluck(note(91), 0.3), 0.12), (bell(note(96), 0.9), 0.18, 0.7)), 0.75)
    tink = bell(note(90), 0.35, 0.25, ((1, 1), (2.76, 0.6), (5.4, 0.35), (8.9, 0.2)))
    save("tink", tink, 0.55)
    tt = t_axis(0.09)
    save("step", band_noise(len(tt), 300, 2500, False) * env(len(tt), 0.004, 0.03), 0.22)
    n = SR
    t = np.arange(n) / SR
    saw = sum(np.sin(2 * np.pi * 190 * k * t) / k for k in range(1, 9))
    buzz = saw * (0.7 + 0.3 * np.sin(2 * np.pi * 31 * t))
    save("buzz_loop", buzz, 0.4, fade_out=False)
    tt = t_axis(0.5)
    alert = mix((pluck(note(76), 0.2, 1.0), 0), (pluck(note(83), 0.3, 1.0), 0.08))
    save("alert", alert, 0.5)
    # --- Kampf ---------------------------------------------------------------
    tt = t_axis(0.18)
    f = 160 * np.exp(-tt * 18) + 50
    hit = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt * 20) + 0.5 * band_noise(len(tt), 800, 5000, False) * np.exp(-tt * 60)
    save("hit", hit, 0.7)
    tt = t_axis(0.4)
    f = 120 * np.exp(-tt * 10) + 40
    heavy = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt * 9) + 0.7 * band_noise(len(tt), 300, 4000, False) * np.exp(-tt * 25)
    save("hit_heavy", heavy, 0.9)
    tt = t_axis(0.16)
    save("swing", band_noise(len(tt), 900, 5000, False) * np.sin(np.pi * tt / 0.16) ** 2, 0.35)
    tt = t_axis(0.7)
    gl = sum(sine(note(m) * (1 + 0.5 * tt / 0.7), tt) for m in (79, 83, 86)) * env(len(tt), 0.05, 0.4, 3)
    save("heal", gl, 0.45)
    tt = t_axis(1.0)
    boom = np.sin(2 * np.pi * np.cumsum(60 * np.exp(-tt * 3) + 30) / SR) * np.exp(-tt * 4) + 0.6 * band_noise(len(tt), 100, 1500, False) * np.exp(-tt * 6)
    save("boom", boom, 0.95)
    tt = t_axis(0.9)
    warn = (sine(note(45), tt) + 0.5 * sine(note(46), tt)) * (np.sin(2 * np.pi * 5 * tt) > 0) * env(len(tt), 0.01, 0.6, 2)
    save("warn", warn, 0.5)
    save("win", mix((pluck(note(72), 0.4), 0), (pluck(note(76), 0.4), 0.12), (pluck(note(79), 0.4), 0.24),
                    (bell(note(84), 1.6), 0.36), (pluck(note(72) / 2, 1.2, 0.2), 0.36, 0.7)), 0.8)
    save("lose", mix((pluck(note(67), 0.6, 0.2), 0), (pluck(note(63), 0.6, 0.2), 0.25), (pluck(note(60), 1.2, 0.2), 0.5)), 0.6)
    tt = t_axis(0.6)
    save("death", band_noise(len(tt), 200, 3000, False) * env(len(tt), 0.01, 0.2) + 0.5 * sine(90, tt) * np.exp(-tt * 8), 0.5)
    # --- Musik: ruhige Spieluhr, 16 Takte, nahtlos ---------------------------
    bpm = 84
    beat = 60 / bpm
    bars = 16
    dur = bars * 4 * beat
    music = np.zeros(int(SR * dur) + SR * 3)
    chords = [(60, 64, 67), (57, 60, 64), (53, 57, 60), (55, 59, 62)]  # C Am F G
    pattern = [0, 1, 2, 1, 3, 2, 1, 2]
    mel = [76, 74, 72, 74, 76, 79, 76, 74, 72, 69, 72, 74, 72, 67, 69, 72]
    for b in range(bars):
        ch = chords[b % 4]
        for k, p in enumerate(pattern):
            m = ch[p % 3] + (12 if p == 3 else 0) + 12
            o = int(SR * (b * 4 * beat + k * beat / 2))
            s = bell(note(m), 1.8, 0.9) * 0.22
            music[o:o + len(s)] += s
        o = int(SR * b * 4 * beat)
        pad = sum(sine(note(x), t_axis(4 * beat)) for x in ch) * env(int(SR * 4 * beat), 0.6, 4 * beat, 1.2) * 0.07
        music[o:o + len(pad)] += pad
        if b % 2 == 0:
            s = bell(note(mel[b]), 2.5, 1.3) * 0.32
            music[o:o + len(s)] += s
            s = bell(note(mel[b + 1]), 2.5, 1.3) * 0.26
            o2 = o + int(SR * 2 * beat)
            music[o2:o2 + len(s)] += s
    n = int(SR * dur)
    tail = music[n:]
    music = music[:n]
    music[:len(tail)] += tail  # Ausklang an den Anfang falten -> nahtlos
    save("music_village", music, 0.55, fade_out=False)
    # Kampfmusik: gleiche Akkorde, schneller, dunkler, mit Puls
    bpm = 120
    beat = 60 / bpm
    bars = 8
    dur = bars * 4 * beat
    music = np.zeros(int(SR * dur) + SR * 2)
    chords = [(57, 60, 64), (53, 57, 60), (55, 58, 62), (52, 56, 59)]  # Am F Gm E
    for b in range(bars):
        ch = chords[b % 4]
        for k in range(8):
            o = int(SR * (b * 4 * beat + k * beat / 2))
            s = pluck(note(ch[0] - 12), 0.25, 0.8) * (0.5 if k % 2 else 0.8)
            music[o:o + len(s)] += s * 0.35
            m = ch[(k * 2) % 3] + 12
            s = pluck(note(m), 0.2, 0.6) * 0.18
            music[o:o + len(s)] += s
        for k in range(4):
            o = int(SR * (b * 4 * beat + k * beat))
            tt = t_axis(0.25)
            kick = np.sin(2 * np.pi * np.cumsum(100 * np.exp(-tt * 25) + 45) / SR) * np.exp(-tt * 14)
            music[o:o + len(kick)] += kick * 0.5
    n = int(SR * dur)
    tail = music[n:]
    music = music[:n]
    music[:len(tail)] += tail
    save("music_battle", music, 0.5, fade_out=False)
    werkstatt()
    ruhig()
    draussen()
    print("ok", sorted(os.listdir(OUT)))


def anvil_hit(freq=880.0, dur=0.9, bright=1.0):
    """Amboss: unharmonische Metall-Teiltöne plus kurzer dumpfer Schlag."""
    t = t_axis(dur)
    y = np.zeros_like(t)
    for m, a, d in ((1.0, 1.0, 5.0), (2.32, 0.6 * bright, 7.0), (3.87, 0.4 * bright, 10.0), (5.4, 0.25 * bright, 14.0), (7.1, 0.15 * bright, 20.0)):
        y += a * sine(freq * m, t) * np.exp(-t * d)
    thump = sine(90, t) * np.exp(-t * 30) * 0.9
    noise = band_noise(len(t), 2000, 9000, False) * np.exp(-t * 80) * 0.6
    return (y * 0.6 + thump + noise) * np.minimum(1, t / 0.0008)


def kick(dur=0.3):
    tt = t_axis(dur)
    return np.sin(2 * np.pi * np.cumsum(110 * np.exp(-tt * 28) + 42) / SR) * np.exp(-tt * 12)


def forge_track(name, bpm, bars=8):
    """Takt-Spur für das Schmieden: Pauke auf 1 und 3, Schellen auf Achteln, Bass-Ostinato in Moll. Nahtlos."""
    beat = 60 / bpm
    dur = bars * 4 * beat
    music = np.zeros(int(SR * dur) + SR * 2)
    chords = [(45, 52), (45, 52), (41, 48), (43, 50), (45, 52), (45, 52), (40, 47), (40, 47)]  # A A F G A A E E
    for b in range(bars):
        root = chords[b % len(chords)]
        for k in range(8):
            o = int(SR * (b * 4 * beat + k * beat / 2))
            hat = band_noise(int(SR * 0.05), 6000, 12000, False) * env(int(SR * 0.05), 0.0005, 0.02) * (0.22 if k % 2 else 0.12)
            music[o:o + len(hat)] += hat
            s = pluck(note(root[k % 2] - (0 if k % 4 < 2 else 12) + 12), beat * 0.45, 0.7) * 0.22
            music[o:o + len(s)] += s
        for k in (0, 2):
            o = int(SR * (b * 4 * beat + k * beat))
            kk = kick()
            music[o:o + len(kk)] += kk * 0.55
        o = int(SR * b * 4 * beat)
        dr = (sine(note(root[0] - 12), t_axis(4 * beat)) + 0.4 * sine(note(root[1] - 12), t_axis(4 * beat))) * env(int(SR * 4 * beat), 0.2, 4 * beat, 1.0) * 0.14
        music[o:o + len(dr)] += dr
    n = int(SR * dur)
    tail = music[n:]
    music = music[:n]
    music[:len(tail)] += tail
    save(name, music, 0.5, fade_out=False)


def werkstatt():
    """Klänge der Werkstatt-Minispiele."""
    save("anvil", anvil_hit(880), 0.85)
    save("anvil_dull", anvil_hit(300, 0.35, 0.2) * np.exp(-t_axis(0.35) * 6), 0.7)
    for bpm in (90, 112, 136):
        forge_track("forge_%d" % bpm, bpm)
    n = SR * 2
    t = np.arange(n) / SR
    pour = band_noise(n, 150, 900) * (0.8 + 0.2 * np.sin(2 * np.pi * 7 * t)) + 0.4 * band_noise(n, 2000, 6000) * (rng.random(n) > 0.97)
    save("pour_loop", pour, 0.6, fade_out=False)
    fire = band_noise(n, 80, 600) * 0.8 + 0.5 * band_noise(n, 1500, 5000) * (rng.random(n) > 0.995)
    save("fire_loop", fire, 0.5, fade_out=False)
    tt = t_axis(0.9)
    save("sizzle", band_noise(len(tt), 3000, 10000, False) * env(len(tt), 0.01, 0.5, 3), 0.6)
    tt = t_axis(0.35)
    save("puff", band_noise(len(tt), 200, 1800, False) * np.sin(np.pi * tt / 0.35) ** 2, 0.6)
    scratch = band_noise(n, 2500, 8000) * (0.6 + 0.4 * np.abs(np.sin(2 * np.pi * 11 * t)))
    save("engrave_loop", scratch, 0.45, fade_out=False)
    tt = t_axis(0.25)
    save("thud", sine(140, tt) * np.exp(-tt * 25) + 0.5 * band_noise(len(tt), 300, 2500, False) * np.exp(-tt * 40), 0.7)
    # Tränke & Schloss
    bub = np.zeros(n)
    for _ in range(26):
        o = int(rng.random() * (n - SR // 5))
        tb = t_axis(0.08)
        f0 = rng.uniform(250, 600)
        bub[o:o + len(tb)] += sine(f0 * (1 + 2.5 * tb / 0.08), tb) * np.sin(np.pi * tb / 0.08) * rng.uniform(0.3, 1.0)
    save("bubble_loop", bub + 0.15 * band_noise(n, 100, 500), 0.5, fade_out=False)
    tt = t_axis(0.3)
    save("plop", sine(180 + 500 * np.exp(-tt * 20), tt) * np.exp(-tt * 14) + 0.3 * band_noise(len(tt), 500, 3000, False) * np.exp(-tt * 30), 0.7)
    tt = t_axis(0.12)
    save("pin", bell(note(96), 0.12, 0.08, ((1, 1), (2.7, 0.5), (5.1, 0.3))) + 0.5 * band_noise(len(tt), 3000, 9000, False) * np.exp(-tt * 90), 0.6)
    tt = t_axis(0.5)
    save("snap", band_noise(len(tt), 1500, 9000, False) * np.exp(-tt * 25) + 0.6 * sine(1900, tt) * np.exp(-tt * 18), 0.8)
    save("hum_loop", 0.7 * sine(220, t) + 0.3 * sine(440, t) + 0.1 * band_noise(n, 2000, 4000), 0.5, fade_out=False)


def ruhig():
    """Geräusche für die ruhigen Spiele: Einsortieren, Angeln, Polieren."""
    # Platschen (Biss / Auswurf)
    tt = t_axis(0.7)
    n = len(tt)
    spl = band_noise(n, 400, 4000, False) * env(n, 0.004, 0.12, 3.0)
    spl += 0.6 * band_noise(n, 150, 900, False) * env(n, 0.01, 0.3, 3.0)
    for k in range(5):
        o = int(SR * (0.08 + 0.07 * k + 0.03 * rng.random()))
        tb = t_axis(0.06)
        spl[o:o + len(tb)] += 0.25 * sine(rng.uniform(500, 900) * (1 + 2 * tb / 0.06), tb) * np.sin(np.pi * tb / 0.06)
    save("splash", spl, 0.7)
    # Rolle: gleichmäßiges Klicken (14 Klicks pro Sekunde, nahtlos)
    n = SR
    t = np.arange(n) / SR
    reel = 0.25 * band_noise(n, 200, 700)
    for k in range(14):
        o = int(k * SR / 14)
        tb = t_axis(0.012)
        reel[o:o + len(tb)] += band_noise(len(tb), 2500, 7000, False) * env(len(tb), 0.0005, 0.004)
    save("reel_loop", reel, 0.45, fade_out=False)
    # Tuch reiben (sanftes Rauschen, kreisend an- und abschwellend)
    n = SR * 2
    t = np.arange(n) / SR
    rub = band_noise(n, 1200, 5000) * (0.55 + 0.45 * np.sin(2 * np.pi * 3 * t) ** 2) + 0.3 * band_noise(n, 300, 1000)
    save("rub_loop", rub, 0.35, fade_out=False)
    # Teich: leises Plätschern, ab und zu ein Vogel
    n = SR * 8
    t = np.arange(n) / SR
    pond = band_noise(n, 120, 700) * (0.6 + 0.4 * np.sin(2 * np.pi * 0.25 * t)) * 0.5
    pond += 0.12 * band_noise(n, 1500, 5000) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.5 * t + 1.0))
    for start, f0 in [(1.2, 2600), (1.45, 3100), (4.6, 2200), (4.75, 2900), (4.95, 2500), (6.7, 3400)]:
        tb = t_axis(0.11)
        chirp = sine(f0 + 900 * np.sin(np.pi * tb / 0.11), tb) * np.sin(np.pi * tb / 0.11) ** 2
        o = int(start * SR)
        pond[o:o + len(tb)] += 0.18 * chirp
    save("pond_loop", pond, 0.4, fade_out=False)
    # Schublade: Holz gleitet, dann ein weiches Klacken
    tt = t_axis(0.35)
    n = len(tt)
    slide = band_noise(n, 300, 1600, False) * np.sin(np.pi * np.minimum(tt / 0.22, 1.0)) * (tt < 0.22)
    knock = np.zeros(n)
    o = int(0.22 * SR)
    tk = tt[:n - o]
    knock[o:] = sine(190, tk) * np.exp(-tk * 30) + 0.5 * band_noise(len(tk), 600, 3000, False) * np.exp(-tk * 60)
    save("drawer", 0.35 * slide + knock, 0.6)
    # volle Schublade: kräftiges Zuschieben + kleines Glöckchen
    tt = t_axis(0.9)
    shut = sine(120, tt) * np.exp(-tt * 18) + 0.6 * band_noise(len(tt), 400, 2500, False) * np.exp(-tt * 35)
    save("drawer_full", mix((shut, 0), (bell(note(88), 0.8), 0.06, 0.35), (bell(note(95), 0.7), 0.16, 0.25)), 0.7)


def draussen():
    """Erz abbauen und Bäume fällen."""
    # Spitzhacke auf Stein: leicht (hell, klein) und schwer (tief, krachend)
    tt = t_axis(0.35)
    n = len(tt)
    save("pick_light", 0.8 * band_noise(n, 2500, 8000, False) * np.exp(-tt * 70) + 0.5 * sine(2100, tt) * np.exp(-tt * 40), 0.6)
    tt = t_axis(0.9)
    n = len(tt)
    heavy = band_noise(n, 80, 900, False) * np.exp(-tt * 9) + 0.7 * sine(70, tt) * np.exp(-tt * 12)
    heavy += 0.5 * band_noise(n, 1500, 6000, False) * np.exp(-tt * 25)
    for k in range(10):   # Geröll rieselt
        o = int(SR * (0.08 + rng.random() * 0.6))
        tb = t_axis(0.03)
        heavy[o:o + len(tb)] += 0.25 * band_noise(len(tb), 1500, 5000, False) * env(len(tb), 0.001, 0.01)
    save("pick_heavy", heavy, 0.85)
    # Edelstein bekommt einen Sprung / zerspringt / springt heraus
    tt = t_axis(0.25)
    save("gem_crack", band_noise(len(tt), 3000, 10000, False) * np.exp(-tt * 50) + 0.4 * sine(3300, tt) * np.exp(-tt * 30), 0.6)
    tt = t_axis(1.1)
    n = len(tt)
    sh = 0.6 * band_noise(n, 2500, 11000, False) * np.exp(-tt * 8)
    for k in range(22):
        o = int(SR * (rng.random() ** 2 * 0.7))
        f0 = rng.uniform(2500, 6500)
        tb = t_axis(0.12)
        sh[o:o + len(tb)] += rng.uniform(0.2, 0.6) * sine(f0, tb) * np.exp(-tb * rng.uniform(30, 60))
    save("gem_shatter", sh, 0.75)
    save("gem_pop", mix((sine(500 + 900 * np.exp(-t_axis(0.25) * 25), t_axis(0.25)) * np.exp(-t_axis(0.25) * 16), 0),
                        (bell(note(93), 0.6), 0.03, 0.5), (bell(note(100), 0.5), 0.09, 0.3)), 0.7)
    # Axt ins Holz: dumpfes "Tock" mit Holzresonanz
    tt = t_axis(0.3)
    n = len(tt)
    chop = 0.7 * sine(230 + 120 * np.exp(-tt * 40), tt) * np.exp(-tt * 22) + 0.5 * sine(470, tt) * np.exp(-tt * 30)
    chop += 0.8 * band_noise(n, 900, 4500, False) * np.exp(-tt * 55)
    save("chop", chop, 0.8)
    # Axt prallt ab (zu hartes Holz)
    tt = t_axis(0.6)
    save("clank", bell(1250, 0.6, 0.35, ((1, 1), (2.76, 0.6), (5.4, 0.3))) + 0.6 * band_noise(len(tt), 2000, 8000, False) * np.exp(-tt * 40), 0.6)
    # Baum knarrt und fällt
    tt = t_axis(1.4)
    n = len(tt)
    f = 90 + 40 * np.sin(2 * np.pi * 1.3 * tt) + 30 * tt
    creak = np.sin(2 * np.pi * np.cumsum(f) / SR) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * f * tt * 0.0 + 2 * np.pi * 23 * tt))) 
    creak = creak * band_noise(n, 200, 1500, False) * 0.8 + 0.4 * creak
    save("creak", creak * np.minimum(1, tt / 0.3) * np.exp(-tt * 1.2), 0.6)
    tt = t_axis(1.6)
    n = len(tt)
    fall = 0.9 * sine(55, tt) * np.exp(-tt * 5) + band_noise(n, 60, 600, False) * np.exp(-tt * 4)
    fall += 0.5 * band_noise(n, 2000, 7000, False) * np.exp(-tt * 3) * np.minimum(1, tt / 0.05)   # Blätter rauschen
    save("tree_fall", fall, 0.9)


if __name__ == "__main__":
    main()
