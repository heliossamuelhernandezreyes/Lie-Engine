"""Project calibrated clay patches onto a fresh 1K radial capture, in object space."""
import argparse
import json
import tempfile
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
import bake
import material

N = 1024
# Coordinates in a 1024-square contact view of the 8192-square source.
# Ends are approximately 10 cm wide. Top and bottom blend three overlapping
# ~4 cm courses; no wall joints are sampled. This is an authored re-skin.
PATCHES = [
    [(828, 61, 904, 93)], [(666, 62, 742, 92)],
    [(219, 12, 364, 39), (303, 269, 446, 299), (547, 835, 693, 862)],
    [(556, 214, 704, 247), (220, 218, 369, 249), (549, 727, 701, 756)],
    [(479, 372, 616, 401)], [(641, 372, 787, 400)],
]
# Axis index and sign of increasing image column and row per cube face.
UV = [(2,-1,1,-1), (2,1,1,-1), (0,1,2,1), (0,1,2,-1), (0,1,1,-1), (0,-1,1,-1)]


def patches(root):
    crops = {box: {} for plane in PATCHES for box in plane}
    for channel in ('Diffuse','nor_gl','Displacement','Rough'):
        with Image.open(root/(channel+'.jpg')) as src:
            for box, vals in crops.items():
                im = src.crop(tuple(8*x for x in box))
                vals[channel] = np.asarray(im, dtype=np.float32)/255
    atlas = {}
    for rect, maps in crops.items():
        srgb = maps['Diffuse']
        linear = np.where(srgb<=.04045, srgb/12.92, ((srgb+.055)/1.055)**2.4)
        gl = maps['nor_gl']*2-1
        # Only the perturbation from this photograph should rotate the scan normal.
        slope = gl[:,:,:2] / np.maximum(.45, gl[:,:,2:])
        slope -= slope.mean((0,1))
        height = maps['Displacement']
        high = height-gaussian_filter(height, 14)
        # Absolute wall height is not calibrated. Cap radial perturbation to
        # 0.15 mm, preserve long-wave shape from the object scan.
        mm = .15*np.tanh(high*62)
        wear = np.clip((srgb[:,:,2]-.24)*4 - high*6, 0, 1)
        atlas[rect] = np.dstack((linear, maps['Rough'], slope, mm, wear))
    return atlas


def bilinear(tex, u, v):
    x = np.clip(u, 0, 1)*(tex.shape[1]-1)
    y = np.clip(v, 0, 1)*(tex.shape[0]-1)
    i = np.minimum(x.astype(np.int32), tex.shape[1]-2)
    j = np.minimum(y.astype(np.int32), tex.shape[0]-2)
    a = (x-i).astype(np.float32)[:,None]
    b = (y-j).astype(np.float32)[:,None]
    return ((1-b)*((1-a)*tex[j,i]+a*tex[j,i+1]) + b*((1-a)*tex[j+1,i]+a*tex[j+1,i+1]))


def project(xyz, normals, atlas):
    # Continuous weights in object space keep the six radial seams consistent.
    q = xyz / np.maximum(np.abs(xyz).max(1,keepdims=True), 1e-7)
    weights = np.maximum((np.abs(q)-.69)/.31, 0)**2
    weights /= weights.sum(1, keepdims=True)
    out = np.zeros((len(xyz), 9), np.float32)
    for face, (ax, sx, ay, sy) in enumerate(UV):
        a = face//2
        ids = np.flatnonzero((weights[:,a]>0) & ((xyz[:,a]>0)==(face%2==0)))
        if not ids.size:
            continue
        u = (xyz[ids, ax]*sx+1)*.5
        v = (xyz[ids, ay]*sy+1)*.5
        plane = PATCHES[face]
        if len(plane)==1:
            data = bilinear(atlas[plane[0]], u, v)
        else:
            data = np.zeros((len(ids),8),np.float32)
            for j, box in enumerate(plane):
                t = v*2.5 - .75*j
                # Adjacent intervals overlap by a quarter of their width.
                k = np.clip(np.minimum(t*4 if j else 1, (1-t)*4 if j<2 else 1),0,1)
                use = k>0
                data[use] += bilinear(atlas[box], u[use], t[use]) * k[use,None]
        data *= weights[ids,a,None]
        out[ids,:4] += data[:,:4]
        out[ids,4+ax] += sx*data[:,4]
        out[ids,4+ay] -= sy*data[:,5]  # GL +Y is opposite the image rows
        out[ids,7:] += data[:,6:]
    perturb = out[:,4:7]
    perturb -= normals * (normals*perturb).sum(1,keepdims=True)
    n = normals + .84*perturb
    out[:,4:7] = n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-7)
    return out


def shade(temp, dest, side, extent, atlas):
    def load(key, fmt):
        return np.fromfile(temp/f'{key}-{side}.bin',fmt).reshape(N,N,-1).astype(np.float32)
    rad = load('radial','<f2')
    normals = load('normal','u1')[:,:,:3]*(2/255)-1
    scan = load('rgb','u1')[:,:,:3]/255
    uv = (np.arange(N,dtype=np.float32)+.5)*2/N-1
    packed = np.empty((N,N,8), np.uint8)
    altered = np.empty((N,N), '<f2')
    for start in range(0,N,64):
        sl = slice(start,start+64)
        ray = bake.cube(side,*np.meshgrid(uv,uv[sl]))
        local = ray*rad[sl]
        p = project(local.reshape(-1,3), normals[sl].reshape(-1,3), atlas).reshape(64,N,9)
        # Retain mottling from the scan. All RGB operations here are linear.
        p[:,:,:3] *= np.clip(.79+scan[sl].mean(2,keepdims=True)*1.45,.82,1.65)
        p[:,:,:3] += .075 * scan[sl]
        packed[sl,:,:4] = np.rint(255*np.clip(p[:,:,:4],0,1))
        packed[sl,:,4:7] = np.rint(127.5*(1+p[:,:,4:7]))
        packed[sl,:,7] = np.rint(255*p[:,:,8])
        altered[sl] = np.clip(rad[sl,:,0]+p[:,:,7]*.001/np.linalg.norm(ray*extent,axis=2), .1, 1)
    packed[:,:,:4].tofile(dest/f'rgb-{side}.bin')
    packed[:,:,4:].tofile(dest/f'normal-{side}.bin')
    altered.tofile(dest/f'radial-{side}.bin')


def grain(dest, atlas):
    """Tile only the high-frequency signal, with a 32-texel overlap."""
    src = atlas[PATCHES[3][1]]
    luma = src[:,:,:3] @ np.array([.2126,.7152,.0722],np.float32)
    signal = np.dstack((src[:,:,4],-src[:,:,5],luma))
    signal -= gaussian_filter(signal,(2.4,2.4,0))
    signal /= np.array([.45,.45,.08], np.float32)
    # Consecutive sections of the same brick form a continuous 2D cycle.
    w = (np.arange(32,dtype=np.float32)+.5)/32
    w = w*w*(3-2*w)
    bands = [signal[12:236,i:i+544].copy() for i in (32,608)]
    rows = []
    for i, strip in enumerate(bands):
        row = strip[:192].copy()
        row[:32] = (1-w[:,None,None])*bands[1-i][192:] + w[:,None,None]*row[:32]
        rows.append(row)
    strip = np.vstack(rows)
    tile = strip[:,:512].copy()
    tile[:,:32] = (1-w[None,:,None])*strip[:,512:] + w[None,:,None]*tile[:,:32]
    encoded = np.full((384,512,4), 255, np.uint8)
    encoded[:,:,:3] = np.rint(127.5*(1+np.clip(tile,-1,1)))
    encoded.tofile(dest/'grain.bin')


def build(scan, images, root):
    lock = material.sources(images)
    original = json.loads((root/'bank/capture.json').read_text())
    v,f,c,n = bake.source(scan)
    extent = v.max(0)
    if original['scan_sha256']!=bake.SCAN or original['extents']!=extent.tolist():
        raise ValueError('Mismatched scan')
    dest = root/'photo'
    dest.mkdir(exist_ok=True)
    atlas = patches(images)
    grain(dest, atlas)
    with tempfile.TemporaryDirectory() as directory:
        temp = Path(directory)
        records = bake.capture(temp, v, f, c, n, extent, resolution=N)
        for face in range(6):
            shade(temp, dest, face, extent, atlas)
            print('Photo face', face, flush=True)
    meta = dict(schema='lie2.photo.v1', resolution=N, scan_sha256=bake.SCAN, extents=extent.tolist(),
                input=lock, patches_1024=PATCHES, grain_size=[512,384], capture=records, max_relief_mm=.15,
                channels=['linear RGB + roughness','object normal + patina mask','radius float16','grain slopes XY + luminance detail + unused'],
                bytes={p.name:p.stat().st_size for p in sorted(dest.glob('*.bin'))},
                sha256={p.name:bake.sha(p) for p in sorted(dest.glob('*.bin'))})
    if len(meta['sha256'])!=19:
        raise ValueError('Wrong file set')
    (dest/'photo.json').write_text(json.dumps(meta,indent=2)+'\n')
    import relief
    relief.generate(root)


if __name__=='__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('scan','images','stage'):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    build(args.scan, args.images, args.stage)
