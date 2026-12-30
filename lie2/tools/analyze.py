"""Validate a Lab 01 through Lab 08 report or ZIP against the mirrored design and recompute its statistics."""
import argparse
import hashlib
import zipfile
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


def endurance(r):
    start, blocks = r['start'], r['blocks']
    scene = start['scenario']
    check(scene in (1,2,3) and start['mask']==r['target']==11 and start['mode']=='wall', 'Wrong sustained mode')
    check(r['route'] in ('overview','close','fixed') or (scene==1 and r['route']=='edge'), 'Bad route')
    check(len(r['summary'])==1 and r['summary'][0]['count']==COUNTS[scene]==start['pieces'], 'Bad scene')
    dt, n = r['interval_us'], r['intervals']
    check(1<=n<=15 and len(blocks)==n and dt>=10000 and r['cycle_us']==20000000, 'Wrong sustained duration')
    check(r['test_duration'] is ((dt,n)!=(60000000,15)), 'Incorrect test label')
    check(sum(b['frames'] for b in blocks)==r['measured'], 'Wrong frame count')
    elapsed=0
    for i,b in enumerate(blocks,1):
        frames=b['frames']
        check(type(frames) is int and frames>0 and 0<=b['over_25_ms']<=frames and b['index']==i, 'Bad block')
        check(0<=b['gpu_n']<=frames and 0<b['longest_us']<=b['elapsed_us'], 'Bad timers')
        check(math.isclose(1e6*frames/b['elapsed_us'],b['fps'],rel_tol=1e-6), 'Wrong FPS')
        for key in ('frame_p95_ms','gpu_p50_ms','gpu_p95_ms'):
            check(b[key] is None or 0<b[key]<=500, 'Bad percentile')
        check(b['gpu_n'] or b['gpu_p50_ms'] is b['gpu_p95_ms'] is None, 'Missing GPU data')
        elapsed+=b['elapsed_us']
        check(0<=elapsed-i*dt<b['longest_us'], 'Wrong time boundary')
    return dict(test_duration=r['test_duration'],size=r['size'],route=r['route'],gpu=r['gpu'],
                seconds=elapsed/1e6,change_fps_pct=round(100*(blocks[-1]['fps']/blocks[0]['fps']-1),3),
                rows=blocks,note=r['scope'])


VISIBILITY = ['pixel','sector','off','off','sector','pixel']


def validate_selection(row, group, index, n):
    mode=row['mode']
    check(row['casts_shadows'] is (mode!='off') and row['sector_selection'] is (mode=='sector'), 'Wrong light or sector state')
    for key in ['candidate_triangles','active_walls','selector_us']:
        check(len(row[key])==n and all(type(v) is int and v>=0 for v in row[key]), 'Bad selector samples')
    for before, after, active in zip(row['shadow_budget'],row['candidate_triangles'],row['active_walls']):
        check(after<=before and after%12==0 and active<=40 and (active==0)==(after==0), 'Invalid shadow reduction')
        if mode=='pixel':
            check(after==before and active==40, 'Reference lost coverage')
        if mode=='off':
            check(after==active==0, 'Control submitted shadows')
    if mode!='sector':
        check(not any(row['selector_us']), 'Unexpected sector work')
    for field in ('candidate_triangles','active_walls'):
        check(row[field]==group[5-index][field], 'Selection not repeatable')


def analyze(r, manifest=None, photos=None):
    check(r['schema'] in ['lie2-lab/1','lie2-lab/2','lie2-lab/3','lie2-lab/4','lie2-lab/5','lie2-lab/6','lie2-lab/7'] and r['complete'] is True, 'Incomplete or unknown trial')
    cube = r['schema']!='lie2-lab/1'
    sectors = r['schema']=='lie2-lab/7'
    v6 = sectors or r['schema']=='lie2-lab/6'
    if sectors:
        check(r['plan']=='visibility' and r['target']==11 and r['sector_padding_m']==.35
              and r['cache_transforms']==8184 and r['version']=='2.7.0-lab.8', 'Wrong sector setup')
    v5 = v6 or r['schema']=='lie2-lab/5'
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
    if v6:
        screen = r['display']
        w,h = r['size']
        iw,ih = screen['image']
        check(iw>0 and ih>0 and (iw<=screen['window'][0] and ih<=screen['window'][1]),'Image exceeds window')
        check(screen['effective_height']==min(ih,h),'Wrong projected size')
        check((screen['near_px'],screen['far_px'],screen['hysteresis'])==(24,8,.12),'Wrong thresholds')
        if screen['automatic']:
            check(w==max(320,min(1280,int(min(iw,ih*1.6))//16*16)) and h==w*5//8,'Wrong fitted raster')
    check((v6 and r['display']['automatic']) or r['size'] in [[640,400],[960,600],[1280,800]], 'Unexpected settings')
    if manifest:
        check(r['scan_sha256']==manifest['scan_sha256'] and r['bank']==manifest['sha256'], 'Bank mismatch')
    if v6 and r['plan']=='endurance':
        return endurance(r)
    blocks = r['blocks']
    check(len(r['summary']) in [1,4] and blocks, 'Missing or extra scenes')
    scenes = list(range(4)) if len(r['summary'])==4 else [blocks[0]['scenario']]
    orders = [['wall','auto','auto','wall'] if wall and i==1 else order for i in scenes]
    if v5:
        check((sectors or r['plan'] in ('matrix','all','pair')) and (r['plan']=='all')==(len(scenes)==4), 'Bad plan')
        check(r['target']==0 if r['plan']=='matrix' else type(r['target']) is int and (1<=r['target']<=7 or (v6 and r['target']==11)), 'Bad target')
        check(r['plan']!='all' or r['target']==7,'Wrong all-scenes preset')
        limits = r['relief']
        check(limits['schema']=='lie2.limits.v1' and limits['format']=='RG8' and limits['bytes']==49152
              and limits['resolution']==64 and limits['padding']==48 and len(limits['sha256'])==64
              and limits['radial']==[r['photo_bank'][f'radial-{n}.bin'] for n in range(6)], 'Wrong limits map')
        orders = []
        for scene in scenes:
            if sectors:
                check(scenes==[3] and route in ('overview','close'),'Wrong visibility scene')
                orders.append(VISIBILITY)
                continue
            if r['plan']=='matrix':
                masks = [0,2,6,4] if scene==0 else [0,1,3,2,6,7,5,4]
            else:
                check(scene!=0 or r['plan']=='all' or not r['target']&1, 'Cannot pack a single brick')
                masks = [0,3,11] if r['target']==11 else [0, r['target'] if scene else r['target'] & 6]
            order = ['pixel' if v==11 else VARIANTS[v] for v in masks]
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
                mask = 11 if sectors or order[j]=='pixel' else VARIANTS.index(order[j])
                packed, simple = mask & 1, mask & 2
                loose = [1,8,16,160][scene]
                groups = [0,1,4,40][scene] if packed else loose
                budget = 12*(groups if packed else COUNTS[scene])
                check(tri==[budget]*n, 'Incorrect visible budget')
                if sectors:
                    validate_selection(row,group,j,n)
                check(len(pose['layout_sha256'])==64 and (scene!=1 or pose['layout_sha256']==layout['sha256']), 'Incorrect layout hash')
                expected_start.update(mode='wall' if packed else 'auto', mask=mask, levels=[], groups=groups,
                                      logical_triangles=budget, shadow_groups=loose if simple else groups,
                                      shadow_triangles=12*COUNTS[scene] if simple else budget)
                if v6:
                    if mask!=11:
                        check(not row['shadow_budget'] and not row['shadow_tiers'],'LOD on control')
                        expected_start.update(tiers=[],panel_levels=[])
                    else:
                        levels=row['start']['panel_levels']
                        check(len(levels)==groups and all(type(x) is int and x in range(3) for x in levels),'Bad LOD')
                        costs=[(200,10,1)] if scene==1 else [(208,46,3),(256,34,4),(280,28,1),(256,34,4)]*(groups//4)
                        first=sum(cost[x] for cost,x in zip(costs,levels))*12
                        counts=[levels.count(t) for t in range(3)]
                        expected_start.update(shadow_triangles=first,shadow_groups=groups,tiers=counts,panel_levels=levels)
                        check(len(row['shadow_tiers'])==len(row['shadow_budget'])==n,'Missing LOD samples')
                        check(counts==row['shadow_tiers'][0] and first==row['shadow_budget'][0],'Wrong first LOD')
                        for nt,b in zip(row['shadow_tiers'],row['shadow_budget']):
                            check(len(nt)==3 and all(type(x) is int and x>=0 for x in nt) and sum(nt)==groups,'Bad tier totals')
                            check(type(b) is int and b%12==0 and sum(c[2] for c in costs)*12<=b<=12*COUNTS[scene],'Bad caster budget')
                        check(row['shadow_budget']==group[2]['shadow_budget'] and row['shadow_tiers']==group[2]['shadow_tiers'],'LOD replay mismatch')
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
            out['frame_over_25_ms'] = sum(x>25 for x in intervals)
            if sectors:
                out['selector_ms']=stats(t/1000 for row in pair for t in row['selector_us'])
                out['shadow_mean']=statistics.mean(x for row in pair for x in row['shadow_primitives'])
                out['candidate_mean']=statistics.mean(x for row in pair for x in row['candidate_triangles'])
                out['active_walls_mean']=statistics.mean(x for row in pair for x in row['active_walls'])
            if mode=='pixel':
                budget = pair[0]['shadow_budget']
                out['shadow_budget_range']=[min(budget),max(budget)]
            result.append(out)
    return dict(route=route,device=r['model'], system=r['system'], gpu=r['gpu'], size=r['size'], rows=result,
                note='Times include scheduling and UI. Shared bank. Timing changes alone do not diagnose temperature.')


def analyze_archive(path, manifest=None, photos=None):
    """Read in memory, bound decompression and verify before interpreting any numbers."""
    plan = [('overview',[1280,800]),('close',[1280,800]),('close',[640,400]),('overview',[640,400])]
    with zipfile.ZipFile(path) as archive:
        files = archive.infolist()
        names = {f.filename for f in files}
        check(len(files) == len(names) and len(names) in (3,6,8), 'Missing or duplicate archive entries')
        check({'RESUMEN.txt','manifest.json'} <= names and sum(f.file_size for f in files) <= 16*1024*1024, 'Invalid ZIP structure')
        check(archive.read('RESUMEN.txt').decode('utf-8').strip(), 'Empty summary')
        meta = json.loads(archive.read('manifest.json'))
        check(meta['schema']=='lie2-zip/1' and meta['complete'] is True and meta['kind'] in ('auto','manual'), 'Incomplete archive')
        auto = meta['kind']=='auto'
        sectors=auto and meta['version']=='2.7.0-lab.8'
        if sectors:
            plan=[('overview',[1280,800]),('close',[1280,800]),('close',[960,600]),('overview',[960,600]),('overview',[640,400]),('close',[640,400])]
        check(len(meta['reports'])==len(files)-2==(len(plan) if auto else 1), 'Incorrect report count')
        results, reference = [], None
        for i, rec in enumerate(meta['reports']):
            name = rec['file']
            check(name in names and name not in ('RESUMEN.txt','manifest.json'), 'Missing report')
            data = archive.read(name)
            check(len(data)==rec['bytes'] and hashlib.sha256(data).hexdigest()==rec['sha256'], 'Report integrity error')
            r = json.loads(data)
            w,h = r['size']
            check(name==f"{i+1:02d}-{r['route']}-{w}x{h}.json", 'Report name mismatch')
            check(all(rec[key]==r[key] for key in ('plan','route','size','measured')) and r['version']==meta['version'], 'Report metadata mismatch')
            result = analyze(r, manifest, photos)
            shortened = r['test_duration'] if r['plan']=='endurance' else (r['measured'],r['warmup'])!=(40,12)
            check(meta['test_duration'] is shortened, 'Invalid trial duration flag')
            if auto:
                check((r['route'],r['size'])==plan[i] and r['plan']==('visibility' if sectors else 'pair') and r['target']==11
                      and r['summary'][0]['count']==10000 and not r['display']['automatic']
                      and r['blocks'][0]['start']['light']==59, 'Incorrect automatic trial')
                identity = [r[k] for k in ('schema','model','system','gpu','engine','bank','photo_bank','relief','measured','warmup')]
                if reference is None:
                    reference = identity
                check(reference==identity, 'Inconsistent automatic trial source')
            results.append(result)
        return dict(kind=meta['kind'], version=meta['version'], test_duration=meta['test_duration'], reports=results)


if __name__=='__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('report', type=Path)
    p.add_argument('--manifest', type=Path)
    p.add_argument('--photos', type=Path)
    args = p.parse_args()
    source = json.loads(args.manifest.read_text()) if args.manifest else None
    photos = json.loads(args.photos.read_text()) if args.photos else None
    if zipfile.is_zipfile(args.report):
        result = analyze_archive(args.report, source, photos)
    else:
        result = analyze(json.loads(args.report.read_text()), source, photos)
    print(json.dumps(result,indent=2,allow_nan=False))
