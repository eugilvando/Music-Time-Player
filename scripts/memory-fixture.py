# Fictional covers and audio for tool/memory_check.dart.
import os, sys, wave
import numpy as np
from PIL import Image, ImageFilter
out = sys.argv[1]; os.makedirs(out + '/covers', exist_ok=True)
rng = np.random.default_rng(1)
total = 0
for i in range(800):
    small = rng.integers(0, 255, (12, 12, 3), dtype=np.uint8)
    img = Image.fromarray(small).resize((1000, 1000), Image.BICUBIC)
    a = np.asarray(img).astype(np.int16) + rng.integers(-9, 9, (1000, 1000, 1))
    f = f'{out}/covers/{i}.jpg'
    Image.fromarray(a.clip(0, 255).astype(np.uint8)).save(f, quality=88)
    total += os.path.getsize(f)
print('average cover KB', total / 800 / 1024)
with wave.open(out + '/song.wav', 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(44100)
    w.writeframes(rng.integers(-3000, 3000, 44100 * 2 * 1200, dtype=np.int16).tobytes())
