"""Makes the two sounds the app plays (android/app/src/main/res/raw).
They are computed here, so there is no licence to keep track of.

Usage: python tool/make_sounds.py   (from the project root)
"""
import math
import os
import struct
import wave

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   'android', 'app', 'src', 'main', 'res', 'raw')


def note(freq, start, length, volume, t):
    """A soft wooden bar: a sine with one overtone that fades faster."""
    t -= start
    if t < 0 or t > length:
        return 0.0
    attack = min(1.0, t / 0.004)
    fade = math.exp(-t * 6 / length)
    tone = math.sin(2 * math.pi * freq * t) + 0.25 * math.exp(-t * 40) * math.sin(2 * math.pi * freq * 4 * t)
    return volume * attack * fade * tone


def save(name, notes, seconds):
    samples = [sum(note(*n, i / RATE) for n in notes) for i in range(int(RATE * seconds))]
    with wave.open(os.path.join(OUT, name), 'wb') as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, s)) * 32767)) for s in samples))


save('tick.wav', [(784, 0, 0.16, 0.45), (1175, 0.05, 0.2, 0.4)], 0.26)
save('success.wav', [(523, 0, 0.4, 0.35), (659, 0.1, 0.4, 0.35), (784, 0.2, 0.4, 0.35), (1047, 0.3, 0.6, 0.4)], 0.9)
