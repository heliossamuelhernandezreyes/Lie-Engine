"""Bound local travel on the six calibrated photo faces, without editing them."""
import hashlib
import json
from pathlib import Path
import sys
import numpy as np


def generate(root):
    source = root / 'photo'
    manifest = json.loads((source / 'photo.json').read_text())
    if manifest['resolution'] != 1024:
        raise ValueError('Lab 05 requires a 1024-pixel radial bank')
    hashes, layers = [], []
    for i in range(6):
        name = f'radial-{i}.bin'
        data = (source / name).read_bytes()
        sha = hashlib.sha256(data).hexdigest()
        if sha != manifest['sha256'][name]:
            raise ValueError('Wrong radial input ' + name)
        hashes.append(sha)
        radius = np.frombuffer(data, '<f2').astype(np.float32).reshape(64, 16, 64, 16)
        if not (np.isfinite(radius).all() and radius.min() > 0 and radius.max() <= 1):
            raise ValueError('Invalid radial values')
        # For a 16-pixel tile include 48 neighbours on each side. Shader
        # rejects face seams and chords longer than 38 texels at LOD 0.
        def pool(fn):
            tiles = fn(radius, axis=(1, 3))
            windows = np.lib.stride_tricks.sliding_window_view(np.pad(tiles, 3, 'edge'), (7, 7))
            return fn(windows, axis=(2, 3))
        lo, hi = pool(np.min), pool(np.max)
        layer = np.stack([np.floor(lo*255)-1, np.ceil(hi*255)+1], axis=-1)
        layers.append(np.clip(layer, 0, 255).astype(np.uint8))
    raw = np.stack(layers).tobytes()
    dest = root / 'relief'
    dest.mkdir(exist_ok=True)
    (dest / 'limits.bin').write_bytes(raw)
    meta = dict(schema='lie2.limits.v1', resolution=64, padding=48, bytes=len(raw),
                sha256=hashlib.sha256(raw).hexdigest(), radial=hashes, format='RG8')
    (dest / 'meta.json').write_text(json.dumps(meta, indent=2)+'\n')
    print('Bounds', meta['bytes'], meta['sha256'])


if __name__ == '__main__':
    generate(Path(sys.argv[1]))
