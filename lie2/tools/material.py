"""Download one CC0 material into an offline master directory, outside Git."""
from pathlib import Path
import argparse
import hashlib
import json
import subprocess
from urllib.parse import urlparse
from PIL import Image

ASSET = 'red_brick'
SCALE = '8k'
MAPS = ('Diffuse', 'Displacement', 'nor_gl', 'Rough')
BASE = 'https://api.polyhaven.com/'
AGENT = 'LieEngine/2.2 (Godot material research; github.com/heliossamuelhernandezreyes/Lie-Engine)'


def download(url, path):
    if urlparse(url).hostname not in {'api.polyhaven.com', 'dl.polyhaven.org'} or not url.startswith('https://'):
        raise ValueError(url)
    subprocess.run(['curl', '-fsS', '--retry', '3', '--max-time', '150', '-A', AGENT, '-o', str(path), url], check=True)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def acquire(dest):
    dest.mkdir(parents=True, exist_ok=True)
    download(BASE+'files/'+ASSET, dest/'files.json')
    download(BASE+'info/'+ASSET, dest/'info.json')
    files = json.loads((dest/'files.json').read_bytes())
    info = json.loads((dest/'info.json').read_bytes())
    lock = dict(asset=ASSET, license='CC0-1.0', url='https://polyhaven.com/a/'+ASSET,
                dimensions_mm=info['dimensions'], authors=info['authors'], resolution=SCALE, maps={})
    for name in MAPS:
        entry = files[name][SCALE]['jpg']
        path = dest/(name+'.jpg')
        download(entry['url'], path)
        with Image.open(path) as im:
            if im.size != (8192, 8192) or path.stat().st_size != entry['size']:
                raise ValueError(name)
        lock['maps'][name] = dict(url=entry['url'], sha256=digest(path), bytes=entry['size'])
        print(name, lock['maps'][name], flush=True)
    (dest/'source-lock.json').write_text(json.dumps(lock, indent=2)+'\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dest', type=Path)
    acquire(parser.parse_args().dest)
