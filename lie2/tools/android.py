"""Export a freshly baked Lab 08 with the repository's Godot Android toolchain."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'tools'))
import lie_runtime_android_build as android

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'android'))
import bridge

PACKAGE = 'org.lieengine.radial.lab08'
VERSION = '2.7.0-lab.8'
CODE = 20708


def preset():
    text = android.PRESET.replace('org.lieengine.wallruntime', PACKAGE).replace('LIE Pared', 'Lie Engine 2.7')
    text = text.replace('version/code=1\n', f'version/code={CODE}\n').replace('0.1.0-runtime-lighting', VERSION)
    text = re.sub('^include_filter=.*$', 'include_filter="bank/*.bin,bank/capture.json,photo/*.bin,photo/photo.json,relief/*.bin,relief/meta.json,ATTRIBUTION.txt"', text, flags=re.M)
    return text.replace('test_*,*.log,*.apk', 'test_*,smoke.gd,*.log,*.apk')


def verify(stage, sdk, output):
    bt = sdk / 'build-tools/36.0.0'
    badging = subprocess.check_output([bt/'aapt', 'dump', 'badging', output], text=True)
    expected = f"package: name='{PACKAGE}' versionCode='{CODE}' versionName='{VERSION}'"
    if expected not in badging or "native-code: 'arm64-v8a'" not in badging:
        raise ValueError('Unexpected package, version or architecture')
    permissions = re.findall(r"^uses-permission[^:]*: name='([^']+)'", badging, flags=re.M)
    if permissions:
        raise ValueError('Unexpected Android permissions ' + str(permissions))
    with zipfile.ZipFile(output) as apk:
        if apk.testzip() is not None:
            raise ValueError('Invalid APK entry')
        record = apk.read('assets/bank/capture.json')
        if record != (stage/'bank/capture.json').read_bytes():
            raise ValueError('Wrong scan manifest')
        manifest = json.loads(record)
        if len(manifest['sha256']) != 33:
            raise ValueError('Wrong bank size')
        for name, sha in manifest['sha256'].items():
            if hashlib.sha256(apk.read('assets/bank/' + name)).hexdigest() != sha:
                raise ValueError('Corrupt file in APK ' + name)
        record_photo = apk.read('assets/photo/photo.json')
        photo = json.loads(record_photo)
        if (record_photo != (stage/'photo/photo.json').read_bytes() or photo['scan_sha256']!=manifest['scan_sha256']
                or len(photo['sha256'])!=19 or 'grain.bin' not in photo['sha256'] or photo['input']!=json.loads((Path(__file__).resolve().parents[1]/'red-brick-8k.json').read_text())):
            raise ValueError('Wrong photo bank')
        for name, sha in photo['sha256'].items():
            if hashlib.sha256(apk.read('assets/photo/' + name)).hexdigest() != sha:
                raise ValueError('Corrupt photo layer ' + name)
        bounds = json.loads(apk.read('assets/relief/meta.json'))
        raw = apk.read('assets/relief/limits.bin')
        if (bounds != json.loads((stage/'relief/meta.json').read_bytes()) or len(raw) != 49152
                or bounds['radial'] != [photo['sha256'][f'radial-{i}.bin'] for i in range(6)]
                or hashlib.sha256(raw).hexdigest() != bounds['sha256']):
            raise ValueError('Wrong relief map')
        if apk.read('assets/ATTRIBUTION.txt') != (stage/'ATTRIBUTION.txt').read_bytes():
            raise ValueError('Wrong attribution')
        if any(name.startswith(('assets/smoke.gd','assets/check.gd','assets/test_')) for name in apk.namelist()):
            raise ValueError('Test script in APK')
        for script in ('downloads','reports_zip','lab','panels','shadow_sectors','adaptive_raster'):
            if not apk.read('assets/'+script+'.gdc'):
                raise ValueError('Missing script ' + script)
        if {name.split('/')[1] for name in apk.namelist() if name.startswith('lib/') and name.endswith('.so')} != {'arm64-v8a'}:
            raise ValueError('Unexpected native libraries')
    return dict(apk=output.name, bytes=output.stat().st_size, sha256=hashlib.sha256(output.read_bytes()).hexdigest(),
                version=VERSION, code=CODE, package=PACKAGE, abi='arm64-v8a', permissions=permissions,
                physical_android_tested=False, signing='debug', verified_bank_files=len(manifest['sha256']), verified_photo_files=len(photo['sha256']),
                scan_sha256=manifest['scan_sha256'], manifest_sha256=hashlib.sha256(record).hexdigest())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ['stage','godot','sdk','keystore','output']:
        parser.add_argument('--'+name, type=Path, required=True)
    parser.add_argument('--bridge',type=Path,help='Use an already compiled, verified bridge folder')
    args = parser.parse_args()
    stage, godot, sdk, key, output = (item.resolve() for item in [args.stage,args.godot,args.sdk,args.keystore,args.output])
    if not (stage/'bank/capture.json').is_file() or not key.is_file() or key.is_relative_to(stage) or output.is_relative_to(stage):
        raise ValueError('Use a baked stage, separate output and external debug keystore')
    if '4.7.2.stable' not in subprocess.check_output([godot,'--version'],text=True):
        raise ValueError('Expected Godot 4.7.2 stable')
    # The shared exporter configures the editor under $HOME/.config.
    os.environ["XDG_CONFIG_HOME"] = str(Path.home()/'.config')
    for src in (Path(__file__).resolve().parents[1]/'app').iterdir():
        if src.is_file() and src.suffix not in {'.import','.uid'} and (stage/src.name).read_bytes() != src.read_bytes():
            raise ValueError('Stale project file ' + src.name)
    with tempfile.TemporaryDirectory() as d:
        work = Path(d)
        dex = args.bridge.resolve() if args.bridge else work/'bridge'
        if not args.bridge:
            bridge.compile_bridge(sdk,dex)
        temporary = work/'template.apk'
        bridge_proof = bridge.template(sdk,dex,temporary)
        (stage/'export_presets.cfg').write_text(preset()+f'custom_template/debug="{temporary}"\n')
        android.export(stage, godot, sdk, key, output)
        bridge.verify(output,bridge_proof)
    report = output.parent/'android-build.json'
    report.unlink(missing_ok=True)  # Shared exporter writes metadata for its own WALL04 preset.
    proof = verify(stage, sdk, output)
    proof["downloads"] = bridge_proof
    report.write_text(json.dumps(proof,indent=2)+'\n')
    print(report.read_text())


if __name__ == '__main__':
    main()
