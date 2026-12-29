// The back faces provide a single exit point per sample, even if the near
// plane cuts through the proxy. All instance transforms in this lab are rigid.
render_mode cull_front, diffuse_burley, specular_schlick_ggx;

uniform samplerCube pigment : filter_linear_mipmap, repeat_disable;
uniform samplerCube shape_normal : filter_linear_mipmap, repeat_disable;
#ifdef PHOTO_BRICK
uniform samplerCube radius_map : filter_linear_mipmap, repeat_disable;
uniform bool adaptive;
uniform bool selective = false;
uniform highp samplerCube limits_map : filter_nearest, repeat_disable;
uniform sampler2D grain_map : filter_linear_mipmap, repeat_enable;
#ifndef PACKED_WALL
varying flat vec2 detail_params;
varying flat vec2 patina;
#else
varying flat highp float center_z;
#endif
#else
uniform samplerCube radius_map : filter_linear, repeat_disable;
#endif
uniform highp vec3 half_extent;
#ifdef PIXEL_LOD
uniform highp float pixel_scale = 1.0;
#endif

varying highp vec3 box_exit;
varying highp mat3 local_to_view;
#ifndef PACKED_WALL
varying flat float radius_lod;
varying float tint;
varying flat vec2 step_params;
#endif

float radius_of(vec3 q) {
    vec3 a = abs(q);
    return max(a.x, max(a.y, a.z));
}

// In coordinates divided by the physical half extents, a cube face has
// infinity norm 1. The captured field is a radial boundary, not an SDF.
float gap(vec3 q, float lod) {
    float r = radius_of(q);
    if (r < 0.00001) {
        return -0.5;
    }
#ifdef PHOTO_BRICK
    return r - textureLod(radius_map, q, lod).r;
#else
    return r - textureLod(radius_map, q, 0.0).r;
#endif
}

#ifdef PIXEL_LOD
float radial_hit(vec3 p, vec3 d, float span, vec2 steps, float lod, float pixels_per_t) {
#else
float radial_hit(vec3 p, vec3 d, float span, vec2 steps, float lod) {
#endif
    // Travel from the entry face, retaining a bracket on the first sampled
    // crossing. Short chords at corners get extra samples relative to length.
    float lo = 0.0;
    float hi = 0.0;
    float above = 0.0;
    float below = 0.0;
    float first_possible = 0.0;
#ifdef PHOTO_BRICK
    bool smooth_tile = false;
    // Interior face only. The endpoint in cube UV is within 38 texels
    // of the entry. The 48-texel halo also covers bilinear taps at mip 3.
    // Clipped entries, short chords, seams and grazing views use full tracing.
    if (selective && span > 0.32) {
        vec3 axis = step(vec3(0.99999), abs(p))*sign(p);
        float speed = -dot(d,axis);
        if (speed > 0.70 && dot(axis,axis) == 1.0 && radius_of(p-axis) < 0.88) {
            vec2 bounds = textureLod(limits_map,p,0.0).rg;
            float depth = dot(p,axis);
            float far_t = max((depth-bounds.y)/speed,0.0);
            vec3 end_pt = p + d*far_t;
            smooth_tile = bounds.y-bounds.x < 0.09;
            if (far_t > steps.x && far_t < span &&
                    radius_of(end_pt / max(bounds.y,0.001)-p) < 0.074) {
                first_possible = far_t;
            }
        }
    }
#endif
    // Follow the same discrete steps as Auto. Omit only texture taps
    // before the conservative bound. Sample both ends of the first
    // potential interval, so edges retain their original bracket.
    bool skipped = first_possible>0.0;
    if (!skipped) {
        below = max(gap(p,lod),0.0);
    }
    for (int i=0; i<48; i++) {
        lo = hi;
        above = below;
        hi = min(span, lo + min(steps.x + steps.y * float(i), 0.09 * span));
        if (skipped) {
            if (hi < first_possible && i<47) { continue; }
            above = max(gap(p+d*lo,lod),0.0);
            skipped = false;
        }
        below = gap(p+d*hi,lod);
        if (below <= 0.0 || hi >= span) { break; }
    }
    if (below > 0.0) { return -1.0; }
    // Bounded secant refinement prevents extrapolation at chipped edges.
    for (int k=0; k<2; k++) {
#ifdef PIXEL_LOD
        // Preserve the hit/miss test and its bracket. Only omit refinements
        // whose remaining span is small at the effective pixel density.
        if ((hi-lo)*pixels_per_t <= 0.32) { break; }
#endif
        float mid = mix(lo, hi, clamp(above/max(above-below,0.000001),0.12,0.88));
        float g = gap(p+d*mid,lod);
#ifdef PHOTO_BRICK
        // A nearly converged secant on the interior can finish one tap early.
        // Retain the second refinement on steep or ambiguous crossings.
        if (smooth_tile && k==0 && abs(g)<0.00012 && above-below>0.6*(hi-lo)) {
            return mid;
        }
#endif
        if (g > 0.0) {
            lo = mid;
            above = g;
        } else {
            hi = mid;
            below = g;
        }
    }
    float t = mix(lo,hi,clamp(above/max(above-below,0.000001),0.0,1.0));
    return t;
}

#ifdef PHOTO_BRICK
vec2 adaptive_steps(float size_px) {
    return mix(vec2(0.016,0.00115),vec2(0.043,0.016),1.0-smoothstep(28.0,220.0,size_px));
}

vec2 photo_detail(float size_px) {
    return vec2(-.70*smoothstep(160.0,720.0,size_px),smoothstep(460.0,1200.0,size_px));
}
#endif
#ifdef PACKED_WALL
#include "res://wall_trace.gdshaderinc"
#endif

void vertex() {
#ifdef PACKED_WALL
    box_exit = VERTEX;
    local_to_view = mat3(MODELVIEW_MATRIX);
    center_z = MODELVIEW_MATRIX[3].z;
#else
    box_exit = VERTEX / half_extent;
    local_to_view = mat3(MODELVIEW_MATRIX);
    tint = INSTANCE_CUSTOM.r;
    // One rule for the whole brick, independent of which face rasterized.
    float z = (PROJECTION_MATRIX[3][3] > 0.5) ? 1.0 : max(-MODELVIEW_MATRIX[3].z, 0.001);
    float size_px = half_extent.x * VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]) / z;
#ifdef PHOTO_BRICK
    patina = INSTANCE_CUSTOM.gb;
    detail_params = photo_detail(size_px);
    // Same trace near the camera. For small bricks use a continuous blend
    // of prefiltered radial levels, and increase the step only gradually.
    radius_lod = adaptive ? clamp(log2(256.0/max(size_px,1.0)),0.0,3.0) : 0.0;
    step_params = adaptive ? adaptive_steps(size_px) : vec2(0.016,0.00115);
#else
    radius_lod = 0.0;
    step_params = size_px >= 96.0 ? vec2(0.016, 0.00115) : vec2(0.035, 0.015);
#endif
#endif
}

void fragment() {
    // Orthographic rays also cover the directional shadow pass.
    highp vec3 ray = (PROJECTION_MATRIX[3][3] > 0.5) ? vec3(0.0,0.0,-1.0) : VERTEX;
    highp vec3 d = (transpose(local_to_view) * ray) / half_extent;
    d /= max(radius_of(d), 0.000001);
#ifdef PACKED_WALL
    vec3 hit, offset, axes, style;
    vec2 detail_params;
    bool ortho = PROJECTION_MATRIX[3][3] > 0.5;
    vec3 dz_axis = vec3(local_to_view[0].z,local_to_view[1].z,local_to_view[2].z);
    vec3 direction = d*half_extent;
    // Avoid meeting bricks behind the eye when orbiting through the wall.
    float max_span = ortho ? 1e6 : max(0.0,VERTEX.z/dot(direction,dz_axis));
    float scale_px = half_extent.x * VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]);
#ifdef PIXEL_LOD
    scale_px *= pixel_scale;
#endif
    if (!visit_wall(clamp(box_exit,-wall_extent,wall_extent),direction,max_span,scale_px,
                    center_z,dz_axis,ortho,hit,offset,axes,style,detail_params)) { discard; }
    highp vec3 hit_view = VERTEX + local_to_view*offset;
    vec2 patina = style.gb;
    float tint = style.r;
#else
    highp vec3 e = clamp(box_exit, vec3(-1.0), vec3(1.0));
    highp vec3 slab = (vec3(1.0) + sign(d) * e) / max(abs(d),vec3(0.000001));
    float span = min(slab.x,min(slab.y,slab.z));
    highp vec3 p = e - span*d;

    float t = radial_hit(p,d,span,step_params,radius_lod);
    if (t<0.0) { discard; }
    highp vec3 hit = p + d*t;
    highp vec3 hit_view = VERTEX + local_to_view * ((hit-e)*half_extent);
    vec3 axes = vec3(1.0);
#endif
    highp vec4 clip = PROJECTION_MATRIX * vec4(hit_view,1.0);
    float depth = clip.z / max(clip.w,0.000001);
    if (CLIP_SPACE_FAR < -0.5) {
        depth = 0.5 * depth + 0.5;
    }
    if (clip.w <= 0.0 || depth < 0.0 || depth > 1.0) {
        discard;
    }
    DEPTH = depth;
    LIGHT_VERTEX = hit_view;
#ifdef PHOTO_BRICK
    vec4 detail = texture(shape_normal,hit,detail_params.x);
    vec4 clay = texture(pigment,hit,detail_params.x);
    vec3 n = normalize(detail.rgb*2.0-1.0);
    // Close views only. Object-space triplanar slopes stay fixed to the
    // reconstructed hit. They do not modify the trace, silhouette or depth.
    if (detail_params.y > 0.0) {
        vec3 w = n*n;
        w *= w;
        w /= w.x+w.y+w.z;
        highp vec3 pos = hit*half_extent;
        vec2 freq = 1.0/vec2(.040,.030);
        vec2 offset = patina*vec2(.73,.87);
        vec3 a = texture(grain_map,pos.yz*freq+offset).rgb*2.0-1.0;
        vec3 b = texture(grain_map,pos.zx*freq+offset).rgb*2.0-1.0;
        vec3 c = texture(grain_map,pos.xy*freq+offset).rgb*2.0-1.0;
        vec3 slope = vec3(0.0,a.rg)*w.x + vec3(b.g,0.0,b.r)*w.y + vec3(c.rg,0.0)*w.z;
        n = normalize(n+(slope-n*dot(slope,n))*(.51*detail_params.y));
        clay.rgb *= 1.0+.38*detail_params.y*dot(w,vec3(a.b,b.b,c.b));
    }
    NORMAL = normalize(local_to_view * (n*axes));
    // Patina tracks marks in the photo. Both parameters are per instance.
    vec3 kiln = vec3(1.0+patina.x*.11,1.0+patina.x*.015,1.0-patina.x*.13);
    float chalk = patina.y*detail.a;
    ALBEDO = clamp(clay.rgb*tint*kiln + chalk*vec3(.12,.108,.090),vec3(0.0),vec3(1.0));
    ROUGHNESS = clamp(clay.a + chalk*.06, 0.2, 1.0);
#else
    NORMAL = normalize(local_to_view * (texture(shape_normal,hit).rgb*2.0-1.0));
    ALBEDO = texture(pigment,hit).rgb * tint;
    ROUGHNESS = 0.6;
#endif
    METALLIC = 0.0;
}
