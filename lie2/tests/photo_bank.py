"""Independent channel, hash and cross-edge checks on the shipped photo bank."""
from pathlib import Path
import json
import sys
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
import bake
import material


def test(root):
    folder = root/'photo'
    info = json.loads((folder/'photo.json').read_text())
    assert info['scan_sha256']==bake.SCAN and info['resolution']==1024
    assert info['input']==json.loads(material.LOCK.read_text())
    original = json.loads((root/'bank/capture.json').read_text())
    assert original['extents']==info['extents'] and len(info['sha256'])==19
    assert info['grain_size']==[512,384] and info['max_relief_mm']==.15
    assert bake.sha(folder/'grain.bin')==info['sha256']['grain.bin']
    assert info['bytes']['grain.bin']==512*384*4
    tile=np.fromfile(folder/'grain.bin','u1').reshape(384,512,4)[:,:,:3].astype(float)
    assert np.all(tile.std((0,1))>7) and np.max(np.abs(tile.mean((0,1))-127.5))<1
    for axis_id in [0,1]:
        step=np.abs(tile-np.roll(tile,1,axis=axis_id))
        assert step.take(0,axis=axis_id).mean()<1.5*step.mean()
    n = info['resolution']
    extent = np.array(info['extents'])
    edges = {}
    axis = np.arange(1-n,n,2)
    errors = []
    for face in range(6):
        def read(key, dt, count):
            item = folder/f'{key}-{face}.bin'
            assert bake.sha(item)==info['sha256'][item.name]
            assert item.stat().st_size==info['bytes'][item.name]
            return np.fromfile(item,dt).reshape(n,n,count).astype(np.float32)
        rgb = read('rgb','u1',4)/255
        normal = read('normal','u1',4)/255
        radius = read('radial','<f2',1)
        assert np.abs(np.linalg.norm(normal[:,:,:3]*2-1, axis=2)-1).max()<.008
        assert np.min(radius)>.1 and np.max(radius)<=1 and np.isfinite(radius).all()
        assert rgb[:,:,3].std()>.001 and normal[:,:,3].std()>.02 and rgb[:,:,0].std()>.015
        assert (np.abs(rgb[:,:,0]-np.roll(rgb[:,:,0],1,1))).mean()>.001
        for h in (False,True):
            for sign,idx in ((-1,0),(1,-1)):
                a,b = axis,np.full(n,n*sign)
                if h:
                    a,b = b,a
                directions = bake.cube(face,a/n,b/n)
                r = radius[:,idx] if h else radius[idx]
                c = rgb[:,idx,:3] if h else rgb[idx,:,:3]
                for q,depth,color in zip(directions,r,c):
                    key = tuple(q)
                    if key in edges:
                        other,old = edges.pop(key)
                        errors.append([1000*np.linalg.norm(extent*q*(other-depth)), np.abs(old-color).mean()])
                    else:
                        edges[key] = (depth,color)
    assert not edges and len(errors)==12*n
    means = np.mean(errors,axis=0)
    print('Edge neighbours, mean absolute delta in mm and linear RGB',means)
    assert means[0]<.4 and means[1]<.05
    print('PHOTO BANK PASS',len(errors),'paired edge samples')


if __name__=='__main__':
    test(Path(sys.argv[1]))
