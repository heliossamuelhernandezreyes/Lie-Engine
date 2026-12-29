"""Local headless Vulkan test. Extract the actual traversal and trace functions.
Compare against independent brute-force AABB candidates + full Auto tracing.
The instrumentation counts fast-path brackets. No display or timing inference.
"""
from pathlib import Path
import json, os, subprocess, numpy as np, hashlib
app=Path(os.environ.get('LIE2_APP', '../app')).resolve()
os.environ['LIE2_APP'] = str(app)
pixels=os.environ.get('LIE2_PIXELS')=='1'
ext=np.array(json.loads((app/'photo/photo.json').read_text())['extents'])
a=np.stack([np.fromfile(app/f'photo/radial-{i}.bin','<f2').reshape(1024,1024) for i in range(6)])
with open('radius.bin','wb') as file:
 for mip in range(4):
    a.tofile(file)
    a=a.reshape(6,a.shape[1]//2,2,a.shape[2]//2,2).mean((2,4),dtype=np.float32).astype('<f2')
header='''#version 450
#define PHOTO_BRICK
layout(local_size_x=64) in;
struct Sample { vec4 a; vec4 b; };
layout(std430,binding=0) readonly buffer Inputs {Sample entry[];};
layout(std430,binding=1) writeonly buffer Outputs {Sample result[];};
layout(binding=13) uniform samplerCube radius_map;
layout(binding=14) uniform samplerCube limits_map;
layout(binding=15) uniform sampler2D cells;
bool selective=false;
bool used=false;
int samples=0;
const vec3 half_extent=vec3(%s);
const vec2 spacing=vec2(0.202,0.059);
const vec2 grid=vec2(%d,%d);
const float shift_x=%s;
const vec3 wall_extent=vec3(spacing*(0.5*grid+vec2(shift_x,0.0)),half_extent.z);
'''
trace=(app/'trace.gdshaderinc').read_text()
trace=trace[trace.index('float radius_of'):trace.index('#ifdef PACKED_WALL\n#include')]
trace=trace.replace('    float r = radius_of(q);','    samples++;\n    float r = radius_of(q);').replace('    bool skipped = first_possible>0.0;','    used=used||first_possible>0.0;\n    bool skipped = first_possible>0.0;')
wall=(app/'wall_trace.gdshaderinc').read_text()
wall=wall[wall.index('bool visit_wall'):]
tail='''
void main(){
 uint k=gl_GlobalInvocationID.x;
 if (k>=entry.length()) return;
 vec3 exit_pos=entry[k].a.xyz;
 float px=entry[k].a.w;
 vec3 direction=entry[k].b.xyz;
 float span=entry[k].b.w;
 vec3 hit,offset,flip,style; vec2 detail;
 float full=-1.0; float fast=-1.0; float ref=-1.0;
 float initial=0.0;
 float weight=length(direction);
 vec3 entry_pos=exit_pos-direction*span;
 if(visit_wall(exit_pos,direction,span,px,0.0,vec3(0),true,hit,offset,flip,style,detail)){
     full=length(offset);
     initial=style.r;
 }
 float count_full=float(samples);
 selective=true; samples=0;
 if(visit_wall(exit_pos,direction,span,px,0.0,vec3(0),true,hit,offset,flip,style,detail)){
     fast=length(offset);
 }
 float count_fast=float(samples);
 // Independent, unordered slab tests. The Auto reference takes the closest
 // full-trace intersection over every occupied cell of the wall.
 selective=false;
 float ref_weight=0.0;
 for(int r=0;r<int(grid.y);r++){
  for(int c=0;c<int(grid.x);c++){
    vec4 code=texelFetch(cells,ivec2(c,r),0);
    if(code.r==0.0) continue;
    vec3 pivot=vec3((vec2(c,r)+0.5-grid*0.5+vec2((r%2==0?-1.0:1.0)*shift_x,0.0))*spacing,0);
    vec3 v=entry_pos-pivot;
    vec3 inv=1.0/mix(direction,vec3(1e-16),lessThan(abs(direction),vec3(1e-15)));
    vec3 a=(-half_extent-v)*inv,b=(half_extent-v)*inv;
    vec3 u=min(a,b),m=max(a,b);
    float lo=max(max(u.x,u.y),max(0.0,u.z));
    float hi=min(min(m.x,m.y),min(span,m.z));
    if(hi<=lo) continue;
    vec3 axes=vec3(1.0);
    if(int(code.a)%2==1) axes.x=-1.0;
    if(code.a>1.5) axes.y=-1.0;
    axes.z=axes.x*axes.y;
    vec3 p=clamp((v+lo*direction)/half_extent,vec3(-1.0),vec3(1.0))*axes;
    float t=radial_hit(p,axes*direction/half_extent,hi-lo,adaptive_steps(px),clamp(log2(256.0/px),0.0,3.0));
    if (t>=0.0 && (span-lo-t)*weight>ref){ ref=(span-lo-t)*weight; ref_weight=code.r; }
  }
 }
 result[k].a=vec4(ref,full,fast,used?1.0:0.0);
 result[k].b=vec4(count_full,count_fast,initial,ref_weight);
}
'''
if pixels:
    # Enable the new loop exit on the second traversal only. The first
    # traversal retains both refinements. Both use identical textures.
    header+='#define PIXEL_LOD\nbool enabled = false;\n'
    trace=trace.replace('if ((hi-lo)*pixels_per_t <= 0.32) { break; }',
                        'if (enabled && (hi-lo)*pixels_per_t <= 0.32) { used=true; break; }')
    tail=tail.replace('selective=true;', 'enabled=true;').replace('selective=false;', 'enabled=false;')
    tail=tail.replace('clamp(log2(256.0/px),0.0,3.0));','clamp(log2(256.0/px),0.0,3.0),1e8);')

def run(side):
    nx,ny,shift=(20,10,.25) if side==-1 else (10,28,.051/.202)
    (Path('check.comp')).write_text(header%(','.join(map(str,ext)),nx,ny,shift)+trace+wall+tail)
    subprocess.run(['glslangValidator','-V','check.comp','-o','check.spv'],check=True)
    cells=np.zeros((ny,nx,4),'<f4')
    i=0 if side!=1 else 208
    for y in range(ny):
        for x in range(nx):
            if 3<=x<7 and ((side==0 and y<18) or (side==1 and 10<=y<16)): continue
            v=i if side>=0 else (x//5+y//5*4)*25+(y%5)*5+x%5
            cells[y,x]=[.89+.18*((v*71+13)%97)/96, ((v*37+19)%79)/39-1,((v*53+7)%101)/100-.35,int(i*31%17<8)+2*int(i%3==0)]
            i+=1
    cells.tofile('cells.bin')
    if side==-1:
        assert hashlib.sha256(cells.tobytes()).hexdigest()=='f12977b4d49e858427cbac117ca6ff836f049cbb2907d440b093646577553dee'
    rng=np.random.default_rng(28001+side)
    bounds=np.array([(nx*.5+shift)*.202,ny*.5*.059,ext[-1]])
    chords=[]
    for i in range(16):
        pts=rng.uniform(-bounds,bounds,(8192,3))
        dirs=rng.normal(size=pts.shape)
        if i<6: dirs[:]=np.eye(3)[i//2]*(1-2*(i%2))
        elif i<10: dirs[:,2]*=.008
        elif i<13: dirs[:,0:2]*=.15
        dirs/=np.abs(dirs/ext).max(1)[:,None]
        iv=np.where(dirs==0,1e-30,dirs)
        a=(-bounds-pts)/iv;b=(bounds-pts)/iv
        lo=np.minimum(a,b).max(1)
        hi=np.maximum(a,b).min(1)
        chords.append(np.column_stack((pts+dirs*hi[:,None],np.exp2(rng.uniform(1 if pixels else 3,10,len(pts))),dirs,hi-lo)))
    chords=np.vstack(chords).astype('<f4')
    chords.tofile('chords.bin')
    subprocess.run(['./check',str(nx),str(ny)],check=True)
    ref,base,fast,used,fcount,scount,initial,weights=np.fromfile('hits.bin','<f4').reshape(-1,8).T
    assert np.isfinite([ref,base,fast]).all()
    def iou(x,y):return ((x>=0)&(y>=0)).sum()/((x>=0)|(y>=0)).sum()
    def err(x,y):
        k=(x>=0)&(y>=0)
        return np.percentile(np.abs(x[k]-y[k])*1000,[50,95,99,100]).tolist()
    assert iou(base,ref)>.999
    assert iou(base,fast)>.999
    assert used.sum()>100
    if pixels:
        px=chords[:,3]
        far=px<=36
        axial=np.abs(base-fast)*px/(2.0*ext[0])
        assert np.array_equal(base>=0,fast>=0)
        assert not (initial!=weights).any()
        assert (scount<=fcount).all() and (scount[~far]==fcount[~far]).all()
        assert not used[~far].any() and axial[~far].max()<.001
        assert axial.max()<=.321
        assert err(fast,base)[-1]<=4.01
        row=dict(side=side,rays=len(chords),hits=int((base>=0).sum()),mask_iou=float(iou(base,fast)),
                 reference_iou=float(iou(base,ref)),full_samples=int(fcount.sum()),pixel_samples=int(scount.sum()),
                 axial_mm=err(fast,base),max_axial_px=float(axial.max()),refinements_skipped_rays=int(used.sum()),
                 far_rays=int(far.sum()),far_full_samples=int(fcount[far].sum()),far_pixel_samples=int(scount[far].sum()))
        print(json.dumps(row),flush=True)
        return row
    assert err(fast,base)[2] < .02 and err(fast,base)[3] < .1
    assert not (initial!=weights).any()
    row={'side':side,'rays':len(chords),'full_hits':int((base>=0).sum()),'iou_full_vs_brute':float(iou(base,ref)),'iou_selective_vs_full':float(iou(base,fast)),'rays_using_bounds':int(used.sum()),'full_vs_brute_mm':err(base,ref),'selective_vs_full_mm':err(fast,base),'mismatched_style':int((initial!=weights).sum()),'full_radius_samples':int(fcount.sum()),'selective_radius_samples':int(scount.sum())}
    print(json.dumps(row),flush=True)
    return row
out={'scope':'Vulkan compute, real radial and bounds banks, isolated wall sides with CPU-prepared mips. Tests traversal, hit mask and ray distance only. Not Godot raster or mobile timing. Error in mm [p50,p95,p99,max]. -1 wall, 0 door, 1 window, 2 rear.','samples':[run(n) for n in (-1,0,1,2)]}
if pixels:
    out['scope']='Vulkan compute. Four real wall layouts, random chords and projected widths from 2 to 1024 px. Far subset <=36 px. Compare only the refinement exit with packed full steps at the same projected width. Axial p50/p95/p99/max in mm, equivalent axial px, not screen error or FPS.'
Path('pixels.json' if pixels else 'replay.json').write_text(json.dumps(out,indent=2)+'\n')
