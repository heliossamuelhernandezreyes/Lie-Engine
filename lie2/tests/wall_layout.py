"""Check Lab 04 addressing against direct intersection with all 200 boxes.

This is a grid broad phase check. Real radial surface, depth, light and
shadow comparisons are in app/smoke.gd and require Vulkan.
"""
import hashlib
import json
from pathlib import Path
import sys
import numpy as np

DX, DY = .202, .059
PITCH = np.array([DX, DY])
ROW, COL = np.indices((10, 20)).reshape(2, -1)
CENTERS = np.column_stack(((COL - 9.5 + np.where(ROW%2, .25, -.25))*DX, (ROW-4.5)*DY, np.zeros(200)))


def table_hash():
    # Each loose MultiMesh is a 5x5 tile. Custom data uses the order
    # within these tiles, while orientation uses the row-major brick ID.
    i = (COL//5+ROW//5*4)*25 + ROW%5*5 + COL%5
    j = ROW*20+COL
    codes = ((j*31)%17<8).astype(int)+2*(j%3==0)
    table = np.column_stack((.89+.18*((i*71+13)%97)/96, ((i*37+19)%79)/39-1,
                             ((i*53+7)%101)/100-.35, codes)).astype('<f4')
    return hashlib.sha256(table.tobytes()).hexdigest()


def chords(points, directions, half):
    # Slab test in metres with parallel components handled explicitly.
    inv = 1/np.where(np.abs(directions)<1e-12, 1e-30, directions)
    lo, hi = (-half-points)*inv, (half-points)*inv
    return np.minimum(lo, hi).max(-1), np.maximum(lo, hi).min(-1)


def visit(p, d, span):
    # Independent vectorized mirror of the traversal in wall_trace.
    # The goal is to catch skipped candidates, even beyond the first hit.
    sign = np.sign(d)
    seen = np.zeros((len(d), 200), bool)
    t = np.zeros(len(p))
    active = np.ones(len(p),bool)
    for count in range(1,43):
        lookup = (p+t[:,None]*d)/PITCH+sign*.00004
        y = np.floor(lookup[:,1]+5).astype(int)
        run = (y%2)*.5-.25
        x = np.floor(lookup[:,0]+10-run).astype(int)
        active &= (y>=0)&(y<10)
        keep = active & (x>=0)&(x<20)
        seen[keep,y[keep]*20+x[keep]]=True
        center = np.column_stack((x-9.5+run,y-4.5))*PITCH
        t = np.where(np.abs(d)<1e-12,1e15,(center+.5*sign*PITCH-p)/np.where(d==0,1,d)).min(-1)
        active &= t<span
        if not active.any():
            return seen, count
    raise AssertionError('cell budget exceeded')


def run(stage):
    ext = np.array(json.loads((stage/'photo/photo.json').read_text())['extents'])
    wall = np.array([10.25*DX,5*DY,ext[2]])
    assert np.all(ext[:2]<PITCH/2)
    rng = np.random.default_rng(413)
    peak = 0
    rays = 0
    overlaps = 0
    for batch in range(32):
        p = rng.uniform(-wall, wall, (1024,3))
        d = rng.normal(size=p.shape)
        if batch<6:  # exactly axis-parallel, both signs
            d[:] = np.eye(3)[batch//2]*(1-2*(batch%2))
        elif batch<12:
            d[:,2]=0
            d[:,1]*=.2
        elif batch<16:  # long near-horizontal chords
            d[:,2]*=.001
            d[:,1]*=.01
        d /= np.linalg.norm(d,axis=1,keepdims=True)
        near,far=chords(p,d,wall)
        start=p+near[:,None]*d
        seen,n=visit(start[:,:2],d[:,:2],far-near)
        a,b=chords(p[:,None]-CENTERS,d[:,None],ext)
        assert not ((b>a)&~seen).any(), 'possible missed brick'
        peak=max(peak,n)
        overlaps+=int((b>a).sum())
        rays+=len(p)
    print('WALL',rays,'rays,',overlaps,'overlaps, max',peak,'visits, table',table_hash())
    if len(sys.argv)>2:
        assert json.loads(Path(sys.argv[2]).read_text())['wall_layout']['sha256']==table_hash()


if __name__ == '__main__':
    run(Path(sys.argv[1]))
