#!/usr/bin/env python3
"""Gera os sons PROVISÓRIOS do Lote 13 por síntese, sem nenhuma amostra de terceiros.

Por que síntese: assim os sons provisórios não têm dono nenhum além do projeto e não
carregam risco de licença. Eles NÃO são a trilha final (ver docs/audio.md): servem para
testar o ritmo, a mixagem e a música adaptativa até o compositor entregar as faixas reais.

Uso: python3 tools/gerar_sons_provisorios.py   (precisa de numpy e ffmpeg com libvorbis)
Saída: assets/audio/provisorio/{music,sfx}/
"""
import os
import subprocess
import wave

import numpy as np

SR = 22050  # taxa de amostragem baixa de propósito: provisório leve no repositório
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "provisorio")
rng = np.random.default_rng(13)  # semente fixa: rodar de novo gera exatamente os mesmos arquivos


# ---------- utilidades ----------

def t_of(sec):
    return np.arange(int(sec * SR)) / SR


def note(name):
    """'A4' -> frequência. Aceita sustenido com '#'."""
    names = {"C": -9, "C#": -8, "D": -7, "D#": -6, "E": -5, "F": -4, "F#": -3, "G": -2, "G#": -1, "A": 0, "A#": 1, "B": 2}
    return 440.0 * 2 ** ((names[name[:-1]] + 12 * (int(name[-1]) - 4)) / 12)


def env(n, a=0.005, r=0.2, sustain=1.0):
    e = np.ones(n) * sustain
    na, nr = max(1, int(a * SR)), max(1, int(r * SR))
    e[:na] = np.linspace(0, sustain, na) if na < n else e[:na]
    if nr < n:
        e[-nr:] *= np.linspace(1, 0, nr)
    return e


def decay(n, tau):
    return np.exp(-np.arange(n) / SR / tau)


def lowpass(x, cutoff):
    """Filtro passa-baixa de 1 polo (cutoff pode ser escalar ou vetor)."""
    c = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1 - np.exp(-2 * np.pi * c / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def pluck(freq, sec, bright=0.5, damp=0.996):
    """Corda dedilhada (Karplus-Strong): banjo, violão."""
    n = int(sec * SR)
    period = max(2, int(SR / freq))
    buf = rng.uniform(-1, 1, period)
    out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % period]
        nxt = buf[(i + 1) % period]
        buf[i % period] = damp * (bright * buf[i % period] + (1 - bright) * nxt)
    return out * env(n, 0.001, 0.05)


def ep_note(freq, sec):
    """Piano elétrico simples: senoide com sobretom e decaimento."""
    t = t_of(sec)
    x = np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(2 * np.pi * freq * 2 * t) * decay(len(t), 0.3)
    return x * decay(len(t), 1.2) * env(len(t), 0.005, 0.1)


def whistle(freq, sec):
    """Assobio: senoide com vibrato e um pouco de ar."""
    t = t_of(sec)
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t / 0.2, 0, 1)
    phase = 2 * np.pi * np.cumsum(freq * vib) / SR
    air = lowpass(rng.normal(0, 1, len(t)), 3000) * 0.04
    return (np.sin(phase) + air) * env(len(t), 0.04, 0.08)


def kick(sec=0.4):
    t = t_of(sec)
    f = 50 + 90 * np.exp(-t * 30)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * decay(len(t), 0.12)


def snare(sec=0.25):
    n = int(sec * SR)
    return (highpass(rng.normal(0, 1, n), 1500) * 0.6 + np.sin(2 * np.pi * 190 * t_of(sec)) * 0.4) * decay(n, 0.06)


def hat(sec=0.06):
    n = int(sec * SR)
    return highpass(rng.normal(0, 1, n), 6000) * decay(n, 0.015)


def place(track, clip, at, gain=1.0):
    i = int(at * SR)
    if i >= len(track):
        return
    j = min(len(track), i + len(clip))
    track[i:j] += clip[: j - i] * gain


def place_loop(track, clip, at, gain=1.0):
    """Como place, mas o que passa do fim volta para o começo (laço sem emenda)."""
    i = int(at * SR) % len(track)
    for k in range(0, len(clip)):
        track[(i + k) % len(track)] += clip[k] * gain


def normalize(x, peak=0.89):
    m = np.max(np.abs(x))
    return x if m == 0 else x / m * peak


def write_wav(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def write_ogg(path, x):
    tmp = path + ".tmp.wav"
    write_wav(tmp, x)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "3", path], check=True)
    os.remove(tmp)


# ---------- o tema do tio Ray (melodia original do projeto) ----------
# Sol maior, 4 compassos. (nota, duração em tempos)
RAY_THEME = [("G4", 1), ("B4", 0.5), ("D5", 1.5), ("E5", 0.5), ("D5", 0.5), ("B4", 1),
             ("A4", 0.5), ("B4", 0.5), ("G4", 1), ("E4", 1), ("D4", 1.5), ("G4", 2.5)]


def theme_line(bpm, voice, transpose=1.0, gain=1.0):
    beat = 60 / bpm
    total = sum(d for _, d in RAY_THEME) * beat
    out = np.zeros(int(total * SR) + SR)
    pos = 0.0
    for name, d in RAY_THEME:
        place(out, voice(note(name) * transpose, d * beat * 0.95) * gain, pos)
        pos += d * beat
    return out[: int(total * SR)]


# ---------- músicas (cada uma em camadas que tocam juntas e têm o mesmo tamanho) ----------

def chords_pluck(length, bpm, chords, pattern, bright=0.5, gain=0.5):
    out = np.zeros(int(length * SR))
    beat = 60 / bpm
    bar = 4 * beat
    for b in range(int(round(length / bar))):
        ch = chords[b % len(chords)]
        for k, step in enumerate(pattern):
            if step is None:
                continue
            place_loop(out, pluck(note(ch[step]), beat * 1.5, bright), b * bar + k * beat / 2, gain)
    return out


def music_menu():
    bpm = 92
    theme = theme_line(bpm, whistle, gain=0.5)
    length = len(theme) / SR * 2  # tema + respiro
    guitar = chords_pluck(length, bpm, [["G3", "B3", "D4"], ["C3", "E3", "G3"], ["D3", "F#3", "A3"], ["G3", "B3", "D4"]],
                          [0, 1, 2, 1, 0, 1, 2, 1], bright=0.6, gain=0.35)
    mix = guitar.copy()
    place(mix, theme, 0)
    return {"main": normalize(mix)}


def music_auction():
    bpm = 116
    beat = 60 / bpm
    length = 8 * 4 * beat
    chords = [["G2", "D3", "G3"], ["G2", "D3", "G3"], ["C3", "G3", "C4"], ["D3", "A3", "D4"]]
    banjo = chords_pluck(length, bpm, chords, [0, 2, 1, 2, 0, 2, 1, 2], bright=0.85, gain=0.45)
    bass = np.zeros(int(length * SR))
    for b in range(8):
        root = chords[b % 4][0]
        for k in (0, 2):
            place_loop(bass, ep_note(note(root) / 2, beat * 0.9) * 0.9, b * 4 * beat + k * beat)
    base = normalize(banjo + bass, 0.7)
    # camada "quente": bateria seca que entra quando os lances esquentam
    drums = np.zeros(int(length * SR))
    for i in range(32):
        at = i * beat
        place_loop(drums, kick(), at, 0.9 if i % 2 == 0 else 0.0)
        place_loop(drums, snare(), at, 0.5 if i % 2 == 1 else 0.0)
        place_loop(drums, hat(), at + beat / 2, 0.25)
        place_loop(drums, hat(), at, 0.18)
    return {"base": base, "hot": normalize(drums, 0.6)}


def music_opening():
    bpm = 78
    beat = 60 / bpm
    length = 8 * 4 * beat
    chords = [["A3", "C4", "E4", "G4"], ["D3", "F#3", "A3", "C4"], ["G3", "B3", "D4", "F#4"], ["E3", "G3", "B3", "D4"]]
    keys = np.zeros(int(length * SR))
    for b in range(8):
        for n in chords[b % 4]:
            place_loop(keys, ep_note(note(n), 4 * beat), b * 4 * beat, 0.25)
            place_loop(keys, ep_note(note(n), 2 * beat), b * 4 * beat + 2.5 * beat, 0.12)
        place_loop(keys, ep_note(note(chords[b % 4][0]) / 2, 2 * beat), b * 4 * beat, 0.6)
    t = t_of(length)
    keys *= 1 + 0.15 * np.sin(2 * np.pi * 4 * t)  # trêmolo do teclado
    crackle = (rng.random(len(t)) > 0.9993) * rng.uniform(-0.5, 0.5, len(t)) + rng.normal(0, 0.004, len(t))
    drums = np.zeros(len(t))
    for i in range(32):
        place_loop(drums, kick(0.3), i * beat, 0.5 if i % 4 in (0, 2) else 0.0)
        place_loop(drums, snare(0.2) * 0.5, i * beat, 0.35 if i % 4 in (1, 3) else 0.0)
    return {"main": normalize(lowpass(keys, 2500) + drums * 0.6 + crackle)}


def music_workshop():
    bpm = 70
    beat = 60 / bpm
    length = 8 * 4 * beat
    chords = [["E3", "G3", "B3", "E4"], ["C3", "G3", "C4", "E4"], ["G3", "B3", "D4", "G4"], ["D3", "A3", "D4", "F#4"]]
    guitar = np.zeros(int(length * SR))
    for b in range(8):
        ch = chords[b % 4]
        for k, idx in enumerate([0, 1, 2, 3, 2, 1, 2, 3]):
            place_loop(guitar, pluck(note(ch[idx]), beat * 2, 0.45, 0.997), b * 4 * beat + k * beat / 2, 0.4)
    room = lowpass(rng.normal(0, 1, len(guitar)), 400) * 0.02
    return {"main": normalize(guitar + room)}


def music_shop():
    bpm = 96
    beat = 60 / bpm
    length = 8 * 4 * beat
    chords = [["D3", "F3", "A3", "C4"], ["G3", "B3", "D4", "F4"], ["C3", "E3", "G3", "B3"], ["A3", "C#4", "E4", "G4"]]
    keys = np.zeros(int(length * SR))
    bass = np.zeros(int(length * SR))
    swing = beat * 2 / 3
    for b in range(8):
        ch = chords[b % 4]
        for n in ch:
            place_loop(keys, ep_note(note(n), beat), b * 4 * beat + swing, 0.2)
            place_loop(keys, ep_note(note(n), beat), b * 4 * beat + 2 * beat + swing, 0.2)
        for k in range(4):
            place_loop(bass, pluck(note(ch[k % 4]) / 2, beat, 0.3, 0.995), b * 4 * beat + k * beat, 0.7)
    brush = np.zeros(len(keys))
    for i in range(32):
        place_loop(brush, lowpass(rng.normal(0, 1, int(0.12 * SR)), 5000) * decay(int(0.12 * SR), 0.05), i * beat, 0.15)
    radio = keys + bass + brush
    # timbre de rádio de loja: corta graves e agudos
    return {"main": normalize(lowpass(highpass(radio, 250), 3500))}


def music_night():
    length = 24.0
    t = t_of(length)
    drone = (np.sin(2 * np.pi * 55 * t) + 0.5 * np.sin(2 * np.pi * 55.7 * t) + 0.3 * np.sin(2 * np.pi * 82.4 * t))
    drone *= 0.5 + 0.5 * np.sin(2 * np.pi * t / length) ** 2
    hiss = lowpass(rng.normal(0, 1, len(t)), 2000) * 0.03  # fita cassete gasta
    # caixa de música tocando o tema de trás para frente e desafinado
    box = np.zeros(len(t))
    pos = 2.0
    for name, d in reversed(RAY_THEME):
        f = note(name) * 2 * (1 + rng.uniform(-0.012, 0.012))
        tt = t_of(1.5)
        place_loop(box, np.sin(2 * np.pi * f * tt) * decay(len(tt), 0.4) * 0.25, pos)
        pos += d * 0.75
    wobble = 1 + 0.004 * np.sin(2 * np.pi * 0.4 * t)
    idx = np.clip(np.cumsum(wobble) - 1, 0, len(t) - 1).astype(int)
    return {"main": normalize(lowpass(drone, 300) * 0.5 + box[idx] + hiss, 0.6)}


def music_day_end():
    bpm = 84
    theme = theme_line(bpm, lambda f, s: pluck(f, s, 0.55, 0.997), gain=0.6)
    length = len(theme) / SR + 2.0
    out = np.zeros(int(length * SR))
    place(out, theme, 0.3)
    for i, n in enumerate(["G2", "C3", "D3", "G2"]):
        place(out, pluck(note(n), 3.0, 0.4) * 0.5, i * len(theme) / SR / 4)
    return {"main": normalize(out)}


# ---------- efeitos ----------

def sfx_all():
    s = {}
    n = int(2.2 * SR)
    rattle = highpass(rng.normal(0, 1, n), 800) * (0.5 + 0.5 * (np.sin(2 * np.pi * 18 * t_of(2.2)) > 0.6))
    s["door_roll"] = normalize(lowpass(rattle, 3000) * env(n, 0.2, 0.5) + kick(2.2) * 0.3 * np.r_[np.zeros(n - int(0.4 * SR)), np.ones(int(0.4 * SR))][:n], 0.6)
    for i in range(3):  # placa do lance: batida curta de papelão + madeira, 3 variações
        b = lowpass(rng.normal(0, 1, int(0.12 * SR)), 1800 + 400 * i) * decay(int(0.12 * SR), 0.02)
        s["bid_%d" % (i + 1)] = normalize(b + np.sin(2 * np.pi * (300 + 40 * i) * t_of(0.12)) * decay(int(0.12 * SR), 0.03) * 0.5, 0.6)
    s["player_bid"] = normalize(np.r_[s["bid_1"], np.zeros(int(0.03 * SR))] + 0.0, 0.8)
    for i in range(3):  # "dou-lhe uma, duas, três": sininho de balcão subindo
        f = 1200 * (1.12 ** i)
        tt = t_of(0.6)
        s["call_%d" % (i + 1)] = normalize((np.sin(2 * np.pi * f * tt) + 0.4 * np.sin(2 * np.pi * f * 2.76 * tt)) * decay(len(tt), 0.18), 0.5)
    tt = t_of(0.5)  # martelo do leiloeiro
    gavel = lowpass(rng.normal(0, 1, len(tt)), 2500) * decay(len(tt), 0.015) + np.sin(2 * np.pi * 180 * tt) * decay(len(tt), 0.06)
    s["sold"] = normalize(gavel + np.r_[np.zeros(int(0.09 * SR)), gavel[: len(tt) - int(0.09 * SR)] * 0.6])
    for i in range(3):  # fita adesiva rasgando
        n = int((0.35 + 0.1 * i) * SR)
        mod = 0.5 + 0.5 * (rng.random(n) > 0.6)
        s["tape_%d" % (i + 1)] = normalize(highpass(rng.normal(0, 1, n), 2000 + 500 * i) * mod * env(n, 0.01, 0.1), 0.5)
    # suspense: tremolo de caixa (rufar) que fica mais intenso; 4 s, a cena corta no tempo certo
    tt = t_of(4.0)
    roll = highpass(rng.normal(0, 1, len(tt)), 1200) * (0.5 + 0.5 * np.sin(2 * np.pi * (12 + 6 * tt / 4) * tt)) * np.linspace(0.15, 1, len(tt))
    rise = np.sin(2 * np.pi * np.cumsum(200 + 300 * (tt / 4) ** 2) / SR) * np.linspace(0, 0.3, len(tt))
    s["riser"] = normalize(roll * 0.5 + rise, 0.6)
    s["tally"] = normalize(np.sin(2 * np.pi * 2400 * t_of(0.05)) * decay(int(0.05 * SR), 0.01), 0.3)
    s.update(reveal_stingers())
    return s


def reveal_stingers():
    s = {}
    # comum: clique seco de papel e papelão
    n = int(0.15 * SR)
    s["reveal_common"] = normalize(lowpass(rng.normal(0, 1, n), 2200) * decay(n, 0.025), 0.55)
    # incomum: sininho leve
    tt = t_of(0.9)
    s["reveal_uncommon"] = normalize(sum(np.sin(2 * np.pi * f * tt) * decay(len(tt), 0.35) * g for f, g in [(1568, 1), (2093, 0.6), (4180, 0.2)]), 0.6)
    # raro: acorde de cordas subindo
    tt = t_of(1.6)
    sweep = np.clip(tt / 0.8, 0, 1)
    strings = sum(lowpass(2 * ((note(n) * tt) % 1) - 1, 400 + 3000 * sweep) for n in ["G3", "D4", "G4", "B4"])
    s["reveal_rare"] = normalize(strings * env(len(tt), 0.3, 0.6), 0.75)
    # épico: caixa registradora + metais curtos
    tt = t_of(1.4)
    ding = np.sin(2 * np.pi * 2637 * tt) * decay(len(tt), 0.5) + 0.5 * np.sin(2 * np.pi * 3951 * tt) * decay(len(tt), 0.3)
    drawer = np.r_[np.zeros(int(0.15 * SR)), lowpass(rng.normal(0, 1, int(0.25 * SR)), 1200) * decay(int(0.25 * SR), 0.08)]
    brass = np.zeros(len(tt))
    for k, n in enumerate(["G3", "B3", "D4"]):
        bt = t_of(0.5)
        saw = sum(np.sin(2 * np.pi * note(n) * h * bt) / h for h in range(1, 8))
        place(brass, saw * env(len(bt), 0.02, 0.2), 0.35 + 0.0 * k, 0.35)
    s["reveal_epic"] = normalize(ding * 0.6 + np.r_[drawer, np.zeros(len(tt) - len(drawer))] + brass, 0.8)
    # lendário: coro curto + tema do tio Ray triunfal (o meio segundo de silêncio vem da regra, não do arquivo)
    tt = t_of(4.0)
    choir = np.zeros(len(tt))
    for n in ["G3", "D4", "G4", "B4", "D5"]:
        f = note(n)
        for det in (-0.004, 0.0, 0.004):
            ph = 2 * np.pi * f * (1 + det) * tt
            choir += sum(np.sin(ph * h) * a for h, a in [(1, 1), (2, 0.5), (3, 0.35), (4, 0.12)])
    choir = lowpass(choir, 1800) * env(len(tt), 0.15, 1.5)
    theme = theme_line(150, lambda f, sec: sum(np.sin(2 * np.pi * f * h * t_of(sec)) / h for h in range(1, 6)) * env(int(sec * SR), 0.02, 0.1), transpose=2.0, gain=0.25)
    out = choir * 0.08
    place(out, theme[: int(3.4 * SR)], 0.5)
    s["reveal_legendary"] = normalize(out, 0.85)
    return s


def main():
    music = {
        "menu": music_menu(), "auction": music_auction(), "opening": music_opening(), "workshop": music_workshop(),
        "shop": music_shop(), "night": music_night(), "day_end": music_day_end(),
    }
    for cue, layers in music.items():
        for layer, x in layers.items():
            write_ogg(os.path.join(ROOT, "music", "%s_%s.ogg" % (cue, layer)), x)
            print("música", cue, layer, "%.1fs" % (len(x) / SR))
    for name, x in sfx_all().items():
        write_wav(os.path.join(ROOT, "sfx", name + ".wav"), x)
        print("efeito", name, "%.2fs" % (len(x) / SR))


if __name__ == "__main__":
    main()
