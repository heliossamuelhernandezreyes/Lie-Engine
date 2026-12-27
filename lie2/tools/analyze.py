"""Validate a Lab 01 report against the paired design and recompute its statistics."""
import argparse
import json
import math
from pathlib import Path
import statistics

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


def analyze(r, manifest=None):
    check(r['schema']=='lie2-lab/1' and r['complete'] is True, 'Incomplete Lab 01 trial')
    check(r['order']==ORDER and r['size'] in [[640,400],[960,600],[1280,800]], 'Unexpected settings')
    if manifest:
        check(r['scan_sha256']==manifest['scan_sha256'] and r['bank']==manifest['sha256'], 'Bank mismatch')
    blocks = r['blocks']
    check(len(blocks) in (4,16) and len(r['summary'])*4==len(blocks), 'Missing or extra blocks')
    n = r['measured']
    check(isinstance(n,int) and n>=2 and r['warmup']>=2, 'Invalid sample count')
    result = []
    for i, summary in enumerate(r['summary']):
        group = blocks[i*4:i*4+4]
        scene = group[0]['scenario']
        check(scene in range(4) and (len(blocks)==4 or scene==i), 'Unexpected scene')
        check(COUNTS[scene]==summary['count'], 'Wrong count')
        pose = group[0]['start'].copy()
        del pose['mode']
        for j,row in enumerate(group):
            check(row['mode']==ORDER[j] and row['block']==j+1 and row['scenario']==scene, 'Wrong ABBA order')
            check(row['start']==dict(pose,mode=ORDER[j]) and pose['pieces']==COUNTS[scene], 'Start mismatch')
            tri = row['logical_triangles']
            check(len(tri)==n and all(t>0 for t in tri) and tri==group[0]['logical_triangles'], 'Different LOD paths')
            for field in TIMINGS.values():
                check(len(row[field])==n, 'Missing samples')
                for value in row[field]:
                    if value is None and field!='frame_ms':
                        continue
                    check(isinstance(value,(int,float)) and math.isfinite(value) and value>0,'Invalid timing')
        for mode in ['surface','mesh']:
            pair = [row for row in group if row['mode']==mode]
            out = dict(scene=scene, pieces=COUNTS[scene], mode=mode)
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
            a,b = [statistics.median(row['frame_ms']) for row in pair]
            out['frame_median_change_pct'] = round(100*(b/a-1),3)
            out['frame_over_16_67_ms'] = sum(t > 1000/60 for row in pair for t in row['frame_ms'])
            result.append(out)
    return dict(device=r['model'], system=r['system'], gpu=r['gpu'], size=r['size'], rows=result,
                note='Times include scheduling and UI. Shared bank. Timing changes alone do not diagnose temperature.')


if __name__=='__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('report', type=Path)
    p.add_argument('--manifest', type=Path)
    args = p.parse_args()
    print(json.dumps(analyze(json.loads(args.report.read_text()),
                             json.loads(args.manifest.read_text()) if args.manifest else None),indent=2,allow_nan=False))
