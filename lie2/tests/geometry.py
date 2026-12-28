"""Repeatable independent rays against source, radial grid and decimated mesh."""
import hashlib
import json
from pathlib import Path
import sys
import numpy as np
from embreex.rtcore_scene import EmbreeScene
from embreex.mesh_construction import TriangleMesh

def read(path):
    body = path.read_bytes()
    magic,n,f,attributes = map(int,np.frombuffer(body,'<u4',4))
    assert magic == 0x3245494c
    points = np.frombuffer(body,'<f4',3*n,16).reshape(-1,3).copy()
    faces = np.frombuffer(body,'<i4',3*f,16+12*n).reshape(-1,3).copy()
    assert len(body)==16+12*(n+f)+attributes*28*n
    assert np.isfinite(points).all() and faces.min()>=0 and faces.max()<n
    return points,faces

def radius(q, depth):
    # Bilinear lookup, clamped at face borders. GPU seam filtering can differ.
    major=np.abs(q).argmax(1)
    axis=q[np.arange(len(q)),major]
    face=2*major+(axis<0)
    x,y,z=(q/np.abs(axis[:,None])).T
    u=np.choose(face,[-z,z,x,x,x,-x])
    v=np.choose(face,[-y,-y,z,-z,-y,-y])
    size=depth.shape[1]
    def coord(a):
        val=np.clip((a+1)*size*.5-.5,0,size-1)
        lo=np.minimum(val.astype(int),size-2)
        return lo,val-lo
    i,s=coord(u)
    j,t=coord(v)
    r=((1-s)*(1-t)*depth[face,j,i] + (1-s)*t*depth[face,j+1,i] +
       s*(1-t)*depth[face,j,i+1]+s*t*depth[face,j+1,i+1])
    return r

def reconstruct(p,extent,depth):
    return (p*radius(p/extent,depth)[:,None]).astype('<f4')

def cameras():
    a=(np.arange(224)+.5)/112-1
    x,y=np.meshgrid(a,a)
    out=[]
    for yaw,elev,dist in [(0,0,.34),(38,17,.36),(84,-7,.31),(148,-28,.37),
                          (210,52,.37),(300,-47,.4),(19,78,.35),(-21,9,.156)]:
        h,e=np.radians([yaw,elev])
        back=np.array([np.sin(h)*np.cos(e),np.sin(e),np.cos(h)*np.cos(e)])
        right=np.array([np.cos(h),0,-np.sin(h)])
        up=np.cross(back,right)
        dirs=(np.tan(np.deg2rad(22.5))*(x[...,None]*right-y[...,None]*up)-back).reshape(-1,3)
        out.append((yaw,elev,dist,np.tile(back*dist,(len(dirs),1)).astype('f4'),dirs.astype('f4')))
    return out

def trace(p,f,cams):
    s=EmbreeScene()
    mesh=TriangleMesh(s,p,f)
    return [s.run(o,d,output=1) for _,_,_,o,d in cams]

def main(bank,out):
    info=json.loads((bank/'capture.json').read_text())
    for key,h in info['sha256'].items():
        assert hashlib.sha256((bank/key).read_bytes()).hexdigest()==h
    n=info['resolution']
    depth=np.stack([np.fromfile(bank/f'radial-{i}.bin','<f2').reshape(n,n) for i in range(6)])
    assert np.isfinite(depth).all() and (depth>.1).all() and (depth<1.002).all()
    views=cameras()
    original=trace(*read(bank/'source.bin'),views)
    results=[]
    for level,counts in enumerate(info['levels']):
        for kind in ['surface','mesh']:
            p,f=read(bank/f'{kind}-{level}.bin')
            assert len(f)==counts[kind]
            if kind=='surface':
                edges=np.sort(np.concatenate([f[:,[k,(k+1)%3]] for k in range(3)]),axis=1)
                _,multiplicity=np.unique(edges,axis=0,return_counts=True)
                assert (multiplicity==2).all() and len(p)-len(multiplicity)+len(f)==2
                p=reconstruct(p,np.array(info['extents']),depth)
            hits=trace(p,f,views)
            for (yaw,elev,dist,_,_),source,test in zip(views,original,hits):
                a=source['primID']>=0
                b=test['primID']>=0
                assert np.any(a&b)
                z=np.abs(source['tfar'][a&b]-test['tfar'][a&b])*1000
                results.append(dict(level=level,method=kind,yaw=yaw,elevation=elev,distance=dist,
                                    iou=float((a&b).sum()/(a|b).sum()),miss=int((a&~b).sum()),
                                    excess=int((b&~a).sum()),depth_p95_mm=float(np.percentile(z,95))))
    payload=dict(scope='CPU geometry only, 224 square, FOV 45. Fixed LOD stress tests, clamp at cube edges. No GPU timings.',
                 views=len(views),rows=results)
    out.write_text(json.dumps(payload,indent=2)+'\n')
    for l in range(len(info['levels'])):
        for k in ['surface','mesh']:
            subset=[v for v in results if v['level']==l and v['method']==k]
            print(k,l,'min IoU',round(min(r['iou'] for r in subset),5),
                  'worst p95 mm',round(max(r['depth_p95_mm'] for r in subset),4))
    assert all(row['iou']>.95 for row in results if row['level']==0)

if __name__=='__main__':
    main(Path(sys.argv[1]),Path(sys.argv[2]))
