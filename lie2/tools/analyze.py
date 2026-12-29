"""Validate a Lab 01 through Lab 05 report against the mirrored design and recompute its statistics."""
import argparse
import json
import math
from pathlib import Path
import statistics

VARIANTS = ["auto","wall","auto_s","wall_s","auto_r","wall_r","auto_sr","wall_sr"]
ORDER = ['surface', 'mesh', 'mesh', 'surface']
COUNTS = [1, 200, 1000, 10000]
TIMINGS = {'frame': 'frame_ms', 'gpu': 'viewport_gpu_ms', 'cpu': 'viewport_cpu_ms'}


def check(condition, message):
    if not condition:
        raise ValueError(message)


def stats(values):
    data = sorted(v for v in values if v is not None)
    return dict(n=len(data), p50_ms=statistics.median(data) if data else None,
                p95_ms=data[math.ceil(len(data)*0.95)-1] if data else None)


def validate_path(row, group, n, fixed):
    path = row['camera']
    check(path == group[0]['camera'] and len(path) == n, 'Camera mismatch')
    check(all(len(p) == 6 and all(math.isfinite(x) for x in p) for p in path), 'Invalid pose')
    check(not fixed or all(p == path[0] for p in path), 'Camera moved')
    start = row['start']
    check(path[0] == [start['yaw'], start['pitch'], start['distance'], *start['focus']], 'First camera mismatch')
    check(start['logical_triangles'] == row['logical_triangles'][0], 'Wrong initial budget')
    for name in ['visible_primitives', 'shadow_primitives', 'visible_calls', 'shadow_calls']:
        check(len(row[name]) == n and all(type(x) is int and x >= 0 for x in row[name]), 'Invalid viewport counter')


def analyze(r, manifest=None, photos=None):
    check(r['schema'] in ['lie2-lab/1','lie2-lab/2','lie2-lab/3','lie2-lab/4','lie2-lab/5'] and r['complete'] is True, 'Incomplete or unknown trial')
    cube = r['schema']!='lie2-lab/1'
    v5 = r['schema']=='lie2-lab/5'
    wall = v5 or r['schema']=='lie2-lab/4'
    photo = wall or r['schema']=='lie2-lab/3'
    order = ['cube',*ORDER,'cube'] if cube else ORDER
    if photo:
        order = ['cube','photo','auto','auto','photo','cube']
        check(r['photo_resolution']==1024 and len(r['photo_bank'])==19 and 'grain.bin' in r['photo_bank'], 'Wrong photo bank')
        if photos:
            check(r['photo_bank']==photos['sha256'] and r['scan_sha256']==photos['scan_sha256'], 'Photo bank mismatch')
    route = r.get('route') if cube else 'overview'
    check(route in ['fixed','overview','close'] or (photo and route=='macro') or (wall and route=='edge'), 'Unknown route')
    check(r['size'] in [[640,400],[960,600],[1280,800]], 'Unexpected settings')
    if manifest:
        check(r['scan_sha256']==manifest['scan_sha256'] and r['bank']==manifest['sha256'], 'Bank mismatch')
    blocks = r['blocks']
    check(len(r['summary']) in [1,4] and blocks, 'Missing or extra scenes')
    scenes = list(range(4)) if len(r['summary'])==4 else [blocks[0]['scenario']]
    orders = [['wall','auto','auto','wall'] if wall and i==1 else order for i in scenes]
    if v5:
        check(r['plan'] in ('matrix','all','pair') and (r['plan']=='all')==(len(scenes)==4), 'Bad plan')
        check(r['target']==0 if r['plan']=='matrix' else type(r['target']) is int and 1<=r['target']<=7, 'Bad target')
        check(r['plan']!='all' or r['target']==7,'Wrong all-scenes preset')
        limits = r['relief']
        check(limits['schema']=='lie2.limits.v1' and limits['format']=='RG8' and limits['bytes']==49152
              and limits['resolution']==64 and limits['padding']==48 and len(limits['sha256'])==64
              and limits['radial']==[r['photo_bank'][f'radial-{n}.bin'] for n in range(6)], 'Wrong limits map')
        orders = []
        for scene in scenes:
            if r['plan']=='matrix':
                masks = [0,2,6,4] if scene==0 else [0,1,3,2,6,7,5,4]
            else:
                check(scene!=0 or r['plan']=='all' or not r['target']&1, 'Cannot pack a single brick')
                masks = [0, r['target'] if scene else r['target'] & 6]
            order = [VARIANTS[v] for v in masks]
            orders.append(order+order[::-1])
    if wall:
        layout = r['wall_layout']
        check(layout['cells']==[20,10] and layout['bytes']==3200 and layout['reference']=='auto'
              and layout['pitch_m']==[0.202,0.059] and layout['sha256']==
              'f12977b4d49e858427cbac117ca6ff836f049cbb2907d440b093646577553dee', 'Wrong wall layout')
        check(r['orders']==orders, 'Wrong trial orders')
    else:
        check(r['order']==order, 'Wrong trial order')
    check(len(blocks)==sum(map(len,orders)), 'Missing or extra blocks')
    check(route!='fixed' or len(scenes)==1,'Only one scene can use a custom pose')
    check(route!='macro' or scenes==[0],'Macro needs a single brick')
    check(route!='edge' or scenes==[1],'Edge requires the wall')
    n = r['measured']
    check(type(n) is int and n>=2 and r['warmup']>=2, 'Invalid sample count')
    result = []
    for i, summary in enumerate(r['summary']):
        order = orders[i]
        m = len(order)
        start = sum(map(len,orders[:i]))
        group = blocks[start:start+m]
        scene = group[0]['scenario']
        check(scene in range(4) and scene==scenes[i], 'Unexpected scene')
        check(COUNTS[scene]==summary['count'], 'Wrong count')
        baseline = group[int(cube)]
        pose = baseline['start'].copy()
        del pose['mode']
        check(pose['pieces']==COUNTS[scene] and pose['scenario']==scene, 'Wrong starting scene')
        if cube:
            check(pose['light']==blocks[0]['start']['light'],'Lighting changed')
        for j,row in enumerate(group):
            check(row['mode']==order[j] and row['block']==j+1 and row['scenario']==scene, 'Wrong block order')
            expected_start = dict(pose,mode=order[j])
            tri = row['logical_triangles']
            check(len(tri)==n and all(type(t) is int and t>0 for t in tri), 'Invalid triangle counts')
            if v5:
                mask = VARIANTS.index(order[j])
                packed, simple = mask & 1, mask & 2
                loose = [1,8,16,160][scene]
                groups = [0,1,4,40][scene] if packed else loose
                budget = 12*(groups if packed else COUNTS[scene])
                check(tri==[budget]*n, 'Incorrect visible budget')
                check(len(pose['layout_sha256'])==64 and (scene!=1 or pose['layout_sha256']==layout['sha256']), 'Incorrect layout hash')
                expected_start.update(mode='wall' if packed else 'auto', mask=mask, levels=[], groups=groups,
                                      logical_triangles=budget, shadow_groups=loose if simple else groups,
                                      shadow_triangles=12*COUNTS[scene] if simple else budget)
            elif order[j]=='cube' or photo:
                budget = 12 if order[j]=='wall' else 12*COUNTS[scene]
                if wall and scene==1:
                    expected_start['groups'] = 1 if order[j]=='wall' else 8
                expected_start.update(levels=[],logical_triangles=budget)
                check(tri==[budget]*n, 'Wrong cube budget')
            else:
                check(tri==baseline['logical_triangles'], 'Different LOD paths')
            check(row['start']==expected_start, 'Start mismatch')
            if cube:
                validate_path(row,group,n,route=='fixed')
            for field in TIMINGS.values():
                check(len(row[field])==n, 'Missing samples')
                for value in row[field]:
                    if value is None and field!='frame_ms':
                        continue
                    check(isinstance(value,(int,float)) and math.isfinite(value) and value>0,'Invalid timing')
        for mode in order[:m//2]:
            pair = [row for row in group if row['mode']==mode]
            out = dict(scene=scene, pieces=COUNTS[scene], mode=mode)
            counts = pair[0]['logical_triangles']
            out['logical_triangles'] = [min(counts),max(counts)]
            if cube:
                for field in ['visible_primitives','shadow_primitives','visible_calls','shadow_calls']:
                    out[field+'_median'] = statistics.median(x for row in pair for x in row[field])
            for key,field in TIMINGS.items():
                samples = [t for row in pair for t in row[field]]
                computed = stats(samples)
                for metric, expected in computed.items():
                    actual = summary[mode][key][metric]
                    check((actual is None and expected is None) or
                          (actual is not None and expected is not None and math.isclose(actual,expected,abs_tol=1e-6)),
                          f'{key} {metric} inconsistent with raw data')
                out[key] = computed
                out[key]['missing'] = len(samples)-computed['n']
            intervals = [x for row in pair for x in row['frame_ms']]
            out['fps'] = 1000*len(intervals)/sum(intervals)
            if photo:
                check(math.isclose(summary[mode]['fps'],out['fps'],rel_tol=1e-7), 'Wrong throughput')
            a,b = [statistics.median(row['frame_ms']) for row in pair]
            out['frame_median_change_pct'] = round(100*(b/a-1),3)
            out['frame_over_16_67_ms'] = sum(t > 1000/60 for row in pair for t in row['frame_ms'])
            result.append(out)
    return dict(route=route,device=r['model'], system=r['system'], gpu=r['gpu'], size=r['size'], rows=result,
                note='Times include scheduling and UI. Shared bank. Timing changes alone do not diagnose temperature.')


if __name__=='__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('report', type=Path)
    p.add_argument('--manifest', type=Path)
    p.add_argument('--photos', type=Path)
    args = p.parse_args()
    print(json.dumps(analyze(json.loads(args.report.read_text()),
                             json.loads(args.manifest.read_text()) if args.manifest else None,
                             json.loads(args.photos.read_text()) if args.photos else None),indent=2,allow_nan=False))
