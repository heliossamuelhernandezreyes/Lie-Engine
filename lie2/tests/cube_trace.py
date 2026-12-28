"""Independent CPU acceptance test of the box traversal against source triangles."""
import json
import sys
from pathlib import Path

import numpy as np
from geometry import cameras, radius, read, trace


def intersect(origins, rays, extent, field, fine):
    o, v = origins/extent, rays/extent
    safe = np.where(np.abs(v)>1e-12,v,1e-12)
    a, b = (-1-o)/safe,(1-o)/safe
    start = np.maximum(0,np.minimum(a,b).max(axis=1))
    end = np.maximum(a,b).min(axis=1)
    ids = np.nonzero(end>start)[0]
    length = np.max(abs(v[ids]),axis=1)
    p = o[ids]+v[ids]*start[ids,None]
    d = v[ids]/length[:,None]
    span = (end-start)[ids]*length
    samples = np.ones(len(ids))

    def gap(t,k):
        q = p[k]+d[k]*t[:,None]
        r = abs(q).max(axis=1)
        q[r<1.e-5] = [0.,0.,1.]
        return r-radius(q,field)

    hi = np.zeros(len(ids))
    lo = hi.copy()
    k = np.arange(len(ids))
    above = np.maximum(0,gap(lo,k))
    below = above.copy()
    base, slope = (.016,.00115) if fine else (.035,.015)
    for i in range(48):
        lo[k] = hi[k]
        above[k] = below[k]
        hi[k] = np.minimum(span[k],lo[k]+np.minimum(base+slope*i,.09*span[k]))
        below[k] = gap(hi[k],k)
        samples[k]+=1
        k = k[(below[k]>0)&(hi[k]<span[k])]
    k = np.nonzero(below<=0)[0]

    def step(bound):
        f=np.clip(above[k]/np.maximum(above[k]-below[k],1e-6),bound,1-bound)
        return lo[k]+f*(hi[k]-lo[k])

    for _ in range(2):
        t=step(.12)
        g=gap(t,k)
        samples[k]+=1
        front=g>0
        lo[k[front]],above[k[front]]=t[front],g[front]
        hi[k[~front]],below[k[~front]]=t[~front],g[~front]
    hit=np.full(len(o),np.inf)
    hit[ids[k]]=start[ids[k]]+step(0)/length[k]
    return hit, len(ids), samples.mean()


def main(bank,out,photo=None):
    maps = photo if photo else bank
    meta=json.loads((maps/('photo.json' if photo else 'capture.json')).read_text())
    extent=np.array(meta['extents'])
    size=meta['resolution']
    field=np.stack([np.fromfile(maps/f'radial-{i}.bin','<f2').reshape(size,size) for i in range(6)])
    corners,faces=read(bank/'surface-6.bin')
    assert len(corners)==8 and len(faces)==12 and np.allclose(abs(corners),extent)
    views=cameras()
    refs=trace(*read(bank/'source.bin'),views)
    rows=[]
    # The photo mode always uses fine steps. Auto uses these at close range.
    for fine in ([True] if photo else [True,False]):
        for (yaw,pitch,dist,o,v),ref in zip(views,refs):
            z,bound,n=intersect(o,v,extent,field,fine)
            a=ref['primID']>=0
            b=np.isfinite(z)
            err=abs(ref['tfar'][a&b]-z[a&b])*1000
            rows.append(dict(fine=fine,yaw=yaw,pitch=pitch,distance=dist,iou=float((a&b).sum()/(a|b).sum()),
                             depth_p95_mm=float(np.percentile(err,95)),depth_p99_mm=float(np.percentile(err,99)),
                             missing=int((a&~b).sum()),excess=int((b&~a).sum()),
                             rejected_box_pixels=bound-int(b.sum()),avg_field_reads=float(n)))
    out.write_text(json.dumps(dict(scope='CPU only, clamped face borders, axial depth, 224x224',rows=rows),indent=2)+'\n')
    print('Cube minimum IoU',min(r['iou'] for r in rows),'worst p95 (mm)',max(r['depth_p95_mm'] for r in rows))
    assert all(row['iou']>(.996 if row['fine'] else .99) and row['depth_p95_mm']<(.35 if row['fine'] else .85) and row['rejected_box_pixels']>0 for row in rows)


if __name__=='__main__':
    main(Path(sys.argv[1]),Path(sys.argv[2]),Path(sys.argv[3]) if len(sys.argv)>3 else None)
