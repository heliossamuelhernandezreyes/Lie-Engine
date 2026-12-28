shader_type spatial;
// The back faces provide a single exit point per sample, even if the near
// plane cuts through the proxy. All instance transforms in this lab are rigid.
render_mode cull_front, diffuse_burley, specular_schlick_ggx;

uniform samplerCube pigment : filter_linear_mipmap, repeat_disable;
uniform samplerCube shape_normal : filter_linear_mipmap, repeat_disable;
uniform samplerCube radius_map : filter_linear, repeat_disable;
uniform highp vec3 half_extent;

varying highp vec3 box_exit;
varying highp mat3 local_to_view;
varying float tint;

float radius_of(vec3 q) {
    vec3 a = abs(q);
    return max(a.x, max(a.y, a.z));
}

// In coordinates divided by the physical half extents, a cube face has
// infinity norm 1. The captured field is a radial boundary, not an SDF.
float gap(vec3 q) {
    float r = radius_of(q);
    if (r < 0.00001) {
        return -0.5;
    }
    return r - textureLod(radius_map, q, 0.0).r;
}

void vertex() {
    box_exit = VERTEX / half_extent;
    local_to_view = mat3(MODELVIEW_MATRIX);
    tint = INSTANCE_CUSTOM.r;
}

void fragment() {
    // Orthographic rays also cover the directional shadow pass.
    highp vec3 ray = (PROJECTION_MATRIX[3][3] > 0.5) ? vec3(0.0,0.0,-1.0) : VERTEX;
    highp vec3 d = (transpose(local_to_view) * ray) / half_extent;
    d /= max(radius_of(d), 0.000001);
    highp vec3 e = clamp(box_exit, vec3(-1.0), vec3(1.0));
    highp vec3 slab = (vec3(1.0) + sign(d) * e) / max(abs(d),vec3(0.000001));
    float span = min(slab.x,min(slab.y,slab.z));
    highp vec3 p = e - span*d;

    // Travel from the entry face, retaining a bracket on the first sampled
    // crossing. Short chords at corners get extra samples relative to length.
    float lo = 0.0;
    float hi = 0.0;
    float above = max(gap(p),0.0);
    float below = above;
    for (int i=0; i<16; i++) {
        lo = hi;
        above = below;
        hi = min(span, lo + min(0.035 + 0.015 * float(i), 0.16 * span));
        below = gap(p+d*hi);
        if (below <= 0.0 || hi >= span) {
            break;
        }
    }
    if (below > 0.0) {
        discard;
    }
    // Bounded secant refinement prevents extrapolation at chipped edges.
    for (int k=0; k<2; k++) {
        float mid = mix(lo, hi, clamp(above/max(above-below,0.000001),0.12,0.88));
        float g = gap(p+d*mid);
        if (g > 0.0) {
            lo = mid;
            above = g;
        } else {
            hi = mid;
            below = g;
        }
    }
    float t = mix(lo,hi,clamp(above/max(above-below,0.000001),0.0,1.0));
    highp vec3 hit = p + d*t;
    highp vec3 hit_view = VERTEX + local_to_view * ((hit-e)*half_extent);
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
    NORMAL = normalize(local_to_view * (texture(shape_normal,hit).rgb*2.0-1.0));
    ALBEDO = texture(pigment,hit).rgb * tint;
    ROUGHNESS = 0.6;
    METALLIC = 0.0;
}
