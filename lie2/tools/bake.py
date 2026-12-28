"""Build a radial surface and independent mesh controls from the locked Stratford scan."""
from pathlib import Path
import argparse
import hashlib
import json
import shutil
import struct
import sys

import fast_simplification
import numpy as np
from embreex.mesh_construction import TriangleMesh
from embreex.rtcore_scene import EmbreeScene
from scipy.ndimage import distance_transform_edt

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT.parent / 'tools'))
from lie_gltf_vertex_color import load_colored_glb

SCAN = 'b55b9d584fcfa6d7baf9e1d815c02578d91e092efc4cf88a47c23bbee643031b'
N = 512
SEGMENTS = (64, 32, 16, 8, 4, 2, 1)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source(path):
    if sha(path) != SCAN:
        raise ValueError('Wrong scan. See the attribution and source lock.')
    frame = json.loads((ROOT / 'brick-frame.json').read_text())
    rot = np.array(frame['source_to_lie'])
    if not np.allclose(rot.T @ rot, np.eye(3)) or np.linalg.det(rot) < .999:
        raise ValueError('Invalid authored frame')
    points, faces, colors, normals = [], [], [], []
    offset = 0
    for mesh in load_colored_glb(path):
        points.append((mesh.vertices - frame['source_pivot']) @ rot.T * frame['meters_per_source_unit'])
        faces.append(mesh.faces + offset)
        colors.append(mesh.metadata['lie_vertex_colors_linear'])
        normals.append(mesh.vertex_normals @ rot.T)
        offset += len(mesh.vertices)
    v, f, c, n = [np.concatenate(a).astype(t) for a,t in
                  [(points,'<f4'), (faces,'<i4'), (colors,'<f4'), (normals,'<f4')]]
    if len(f) != 500000 or len(v) != 357956 or not np.isfinite(v).all():
        raise ValueError('Source triangle or vertex contract')
    if not np.allclose(v.min(0), -v.max(0), atol=1e-6):
        raise ValueError('The authored pivot is not centered')
    return v, f, c, n


def cube(face, u, v):
    # Godot Cubemap order, Vulkan s and t. Rows run from -1 to +1.
    one = np.ones_like(u)
    return np.stack(((one,-v,-u),(-one,-v,u),(u,one,v),
                     (u,-one,-v),(u,-v,one),(-u,-v,-one))[face], axis=-1)


def cage(k, extent):
    """Closed indexed cuboid. Edge and corner vertices are shared across faces."""
    u, v = np.meshgrid(np.arange(-k,k+1,2), np.arange(-k,k+1,2))
    xyz = np.concatenate([cube(i,u/k,v/k).reshape(-1,3) for i in range(6)])
    points, ids = np.unique(xyz, axis=0, return_inverse=True)
    ids = ids.reshape(6,k+1,k+1)
    a,b,c,d = [ids[:,i:i+k,j:j+k].ravel() for i,j in ((0,0),(0,1),(1,0),(1,1))]
    faces = np.concatenate([np.stack([a,b,c],1),np.stack([c,b,d],1)])
    return (points * extent).astype('<f4'), faces.astype('<i4')


def write_mesh(path, points, faces, attributes=None):
    if (len(faces)<4 or not np.isfinite(points).all() or faces.min()<0
            or faces.max()>=len(points)):
        raise ValueError(path.name)
    with path.open('wb') as out:
        out.write(struct.pack('<4I',0x3245494c,len(points),len(faces),int(attributes is not None)))
        points.astype('<f4').tofile(out)
        faces.astype('<i4').tofile(out)
        if attributes is not None:
            for a in attributes:
                a.astype('<f4').tofile(out)


def capture(bank, vertices, faces, color, normals, extent, resolution=N):
    size = resolution
    scene = EmbreeScene()
    mesh = TriangleMesh(scene, vertices, faces)
    axis = (np.arange(size,dtype=np.float32)+.5)*2/size-1
    u,v = np.meshgrid(axis,axis)
    records = []
    for side in range(6):
        dirs = (cube(side,u,v)*extent).reshape(-1,3)
        # First hit from OUTSIDE gives the outermost radial intersection.
        hit = scene.run(dirs*1.5,-dirs,output=1)
        missing = (hit['primID'] < 0) | (hit['tfar'] >= 1.5)
        if np.count_nonzero(missing)>size*size*.002:
            raise ValueError('Open source surface exceeds permitted pinholes')
        indices = np.arange(len(dirs))
        if missing.any():
            repair = distance_transform_edt(missing.reshape(size,size),return_distances=False,return_indices=True)
            indices = np.ravel_multi_index(repair,(size,size)).ravel()
        tri = faces[hit['primID'][indices]]
        w1,w2 = hit['u'][indices],hit['v'][indices]
        w = np.stack([1-w1-w2,w1,w2],1)
        def interp(attr):
            return np.einsum('ij,ijk->ik',w,attr[tri])
        col = interp(color)
        n = interp(normals)
        n /= np.maximum(np.linalg.norm(n,axis=1)[:,None],1e-10)
        radial = 1.5-hit['tfar'][indices]
        if radial.min() < .1 or radial.max() > 1.001 or not np.isfinite(radial).all():
            raise ValueError('Invalid depth')
        # One shared color/normal pair, all in local linear space.
        for channel,values in [('rgb',col),('normal',n*.5+.5)]:
            rgb8 = np.rint(np.clip(values,0,1)*255).astype(np.uint8)
            rgba = np.column_stack((rgb8,np.full(len(tri),255,np.uint8)))
            rgba.tofile(bank/f'{channel}-{side}.bin')
        radial.astype('<f2').tofile(bank/f'radial-{side}.bin')
        records.append(dict(face=side,filled=int(missing.sum()),min=float(radial.min()),
                            max=float(radial.max()),mean_color=col.mean(0).tolist()))
    return records


def bake(scan, dest):
    verts, faces, rgb, normals = source(scan)
    if dest.exists() and any(dest.iterdir()):
        raise ValueError('Use a fresh output directory')
    dest.mkdir(parents=True,exist_ok=True)
    bank = dest/'bank'
    bank.mkdir()
    extent = verts.max(0)
    records = capture(bank,verts,faces,rgb,normals,extent)
    print('Radial faces', records, flush=True)
    write_mesh(bank/'source.bin',verts,faces[:,::-1],(normals,np.column_stack([rgb,np.ones(len(rgb))])))
    # Weld identical positions on GLB primitive boundaries before simplification.
    welded, inverse = np.unique(verts,axis=0,return_inverse=True)
    indices = inverse.ravel()[faces].astype(np.int32)
    rows = []
    for level,k in enumerate(SEGMENTS):
        shell,grid = cage(k,extent)
        write_mesh(bank/f'surface-{level}.bin',shell,grid)
        points,tri = fast_simplification.simplify(welded.copy(),indices.copy(),target_count=len(grid))
        if len(tri) != len(grid):
            raise ValueError(f'QEM failed at {k}, got {len(tri)}')
        write_mesh(bank/f'mesh-{level}.bin',points,tri[:,::-1])
        rows.append(dict(level=level,segments=k,surface=len(grid),mesh=len(tri)))
        print(rows[-1],flush=True)
    proof = dict(schema='lie2.radial.v1',scan_sha256=SCAN,source_faces=len(faces),
                 source_vertices=len(verts),extents=extent.tolist(),resolution=N,faces=records,
                 levels=rows,bytes={f.name:f.stat().st_size for f in sorted(bank.glob('*.bin'))},
                 sha256={f.name:sha(f) for f in sorted(bank.glob('*.bin'))})
    (bank/'capture.json').write_text(json.dumps(proof,indent=2)+'\n')
    for f in (ROOT/'app').iterdir():
        if f.is_file() and not f.name.endswith(('.uid','.import')):
            shutil.copy2(f,dest/f.name)
    license_text=(ROOT.parent/'tools/licenses/GODOT_LICENSE.txt').read_text()
    (dest/'ATTRIBUTION.txt').write_text((ROOT/'CREDITS.md').read_text()+'\n'+license_text)
    return proof


if __name__=='__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('scan',type=Path)
    parser.add_argument('dest',type=Path)
    args = parser.parse_args()
    bake(args.scan, args.dest)
