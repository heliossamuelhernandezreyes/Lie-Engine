"""Build the Lab 07 Android handoff and add it to a private export template."""
import hashlib, json, re, shutil, subprocess, sys, tempfile, zipfile
from pathlib import Path

SOURCE = Path(__file__).resolve().with_name('LieDownloads.java')

def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def compile_bridge(sdk, out):
    out.mkdir(parents=True,exist_ok=True)
    jar=sdk/'platforms/android-35/android.jar'
    d8=sdk/'build-tools/36.0.0/d8'
    with tempfile.TemporaryDirectory() as temp:
        subprocess.run(['javac','-encoding','UTF-8','-source','8','-target','8','-bootclasspath',jar,'-d',temp,SOURCE],check=True)
        subprocess.run([d8,'--min-api','24','--lib',jar,'--output',out,*sorted(Path(temp).rglob('*.class'))],check=True)
    proof=dict(source_sha256=digest(SOURCE),dex_sha256=digest(out/'classes.dex'),compile_api=35,minimum_api=24)
    (out/'bridge.json').write_text(json.dumps(proof,indent=2)+'\n')
    print(proof)

def template(sdk, bridge, dest):
    proof=json.loads((bridge/'bridge.json').read_text())
    dex=bridge/'classes.dex'
    if proof['source_sha256']!=digest(SOURCE) or proof['dex_sha256']!=digest(dex):
        raise ValueError('Rebuild the Android bridge for this source')
    base=Path.home()/'.local/share/godot/export_templates/4.7.2.stable/android_debug.apk'
    dest.parent.mkdir(parents=True,exist_ok=True)
    if dest.resolve()==base.resolve():
        raise ValueError('The original Godot template must remain unchanged')
    shutil.copyfile(base,dest)
    with zipfile.ZipFile(dest,'a') as z:
        ids=[int(m[1] or '1') for f in z.namelist() if (m:=re.fullmatch(r'classes(\d*)\.dex',f))]
        if sorted(ids)!=list(range(1,len(ids)+1)):
            raise ValueError('Non-contiguous template DEX sequence')
        z.write(dex,f'classes{len(ids)+1}.dex',compress_type=zipfile.ZIP_DEFLATED)
    return proof

def verify(apk, proof):
    with zipfile.ZipFile(apk) as z:
        copies=[n for n in z.namelist() if n.startswith('classes') and n.endswith('.dex')
                and hashlib.sha256(z.read(n)).hexdigest()==proof['dex_sha256']]
        if len(copies)!=1:
            raise ValueError('Missing or duplicate Android bridge')
        print('Bridge verified',copies[0])

if __name__=='__main__':
    compile_bridge(Path(sys.argv[1]),Path(sys.argv[2]))
