"""Acquire the four locked CC0 maps for offline Lie Cube baking."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
from PIL import Image

LOCK = Path(__file__).resolve().parents[1] / 'red-brick-8k.json'
AGENT = 'LieEngine/2.2 (Godot material research at github.com/heliossamuelhernandezreyes/Lie-Engine)'


def verify(path, entry):
    if path.stat().st_size != entry['bytes'] or hashlib.sha256(path.read_bytes()).hexdigest() != entry['sha256']:
        raise ValueError('Incorrect source bytes for ' + path.name)
    with Image.open(path) as im:
        if im.size != (8192, 8192):
            raise ValueError('Incorrect resolution for ' + path.name)


def sources(dest, acquire=False):
    lock = json.loads(LOCK.read_text())
    if acquire:
        dest.mkdir(parents=True, exist_ok=True)
    for name, entry in lock['maps'].items():
        path = dest/(name+'.jpg')
        if acquire and not path.exists():
            with tempfile.TemporaryDirectory(dir=dest) as tmp:
                part = Path(tmp)/path.name
                subprocess.run(['curl', '-fsS', '--proto', '=https', '--retry', '3', '--max-time', '150',
                                '-A', AGENT, '-o', str(part), entry['url']], check=True)
                verify(part, entry)
                part.rename(path)
        verify(path, entry)
        print('Verified', name, entry['sha256'], flush=True)
    return lock


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dest', type=Path)
    sources(parser.parse_args().dest, acquire=True)
