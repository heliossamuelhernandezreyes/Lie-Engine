// A single back face covers the entire wall. Work in metres about the
// centre. Empty slots (zero tint) are true windows or doors.
// Each cell contains at most one entire, non-overlapping scanned brick.
uniform highp sampler2D cells : filter_nearest, repeat_disable;
uniform highp vec3 wall_extent;
uniform highp vec2 spacing;
uniform highp vec2 grid;
uniform highp float shift_x;

// One unit of t advances one half brick on the dominant normalized axis.
// This lets both renderers use the same radial steps and refinement.
bool visit_wall(vec3 exit_pos, vec3 direction, float max_span, float projection_scale,
        float view_z, vec3 dz_axis, bool ortho, out vec3 local_hit, out vec3 offset,
        out vec3 flip, out vec3 style, out vec2 detail) {
    vec3 inv_speed = 1.0 / max(abs(direction), vec3(1e-9));
    vec3 sense = sign(direction);
    vec3 front = (wall_extent + sense*exit_pos) * inv_speed;
    float span = min(max_span, min(front.x, min(front.y,front.z)));
    vec3 entry = exit_pos - span*direction;
    vec2 edge = 0.5*sense.xy*spacing;
    float t = 0.0;
    // <=2*rows + columns + 2 crossings for either 20x10 or 10x28.
    for (int i=0; i<70; i++) {
        vec2 pos = (entry.xy + t*direction.xy)/spacing;
        // Bias only the lookup onto the forward side of a boundary.
        vec2 lookup = pos + sense.xy*0.00004;
        float row = floor(lookup.y + 0.5*grid.y);
        if (row < 0.0 || row >= grid.y) { break; }
        float stagger = (mod(row,2.0)*2.0-1.0)*shift_x;
        float column = floor(lookup.x+0.5*grid.x-stagger);
        vec3 center = vec3((vec2(column+stagger,row)+vec2(0.5)-0.5*grid)*spacing,0.0);
        vec2 crossing = (center.xy + edge - entry.xy)*sense.xy*inv_speed.xy;
        if (abs(direction.x)<1e-9) { crossing.x=1e8; }
        if (abs(direction.y)<1e-9) { crossing.y=1e8; }
        float next_cell = min(crossing.x,crossing.y);
        if (column >= 0.0 && column < grid.x) {
            // Clip to the brick box. Both joints and staggered ends are open.
            vec3 relative = entry-center;
            vec3 a = (-half_extent-relative)*sense*inv_speed;
            vec3 b = ( half_extent-relative)*sense*inv_speed;
            bvec3 parallel = lessThan(abs(direction),vec3(1e-9));
            vec3 low = mix(min(a,b),vec3(-1e8),parallel);
            vec3 high = mix(max(a,b),vec3(1e8),parallel);
            float begin_t = max(t,max(low.x,max(low.y,low.z)));
            float end_t = min(span,min(high.x,min(high.y,high.z)));
            bool outside = any(greaterThan(mix(vec3(0.0),abs(relative),parallel),half_extent));
            if (!outside && end_t>begin_t) {
                vec4 code = texelFetch(cells,ivec2(int(column),int(row)),0);
                if (code.r <= 0.0) {
                    if (next_cell>=span) { break; }
                    t = next_cell;
                    continue;
                }
                float sx = 1.0-2.0*mod(code.a,2.0);
                float sy = 1.0-2.0*floor(code.a*0.5);
                vec3 axes = vec3(sx,sy,sx*sy);
                vec3 p = clamp((relative+begin_t*direction)/half_extent,vec3(-1.0),vec3(1.0))*axes;
                vec3 d = (direction/half_extent)*axes;
                float z = ortho ? 1.0 : max(-(view_z+dot(dz_axis,center)),0.001);
                float size_px = projection_scale/z;
                float lod = clamp(log2(256.0/max(size_px,1.0)),0.0,3.0);
#ifdef PIXEL_LOD
                // Perspective changes rapidly near the eye. Always use the full
                // reference refinements for near-field and macro work.
                // Bound the remaining chord to at most 4 mm even at the horizon.
                float units = size_px > 36.0 ? 1e8 : length(direction)*max(80.0,size_px/(2.0*half_extent.x));
                float dist = radial_hit(p,d,end_t-begin_t,adaptive_steps(size_px),lod,units);
#else
                float dist = radial_hit(p,d,end_t-begin_t,adaptive_steps(size_px),lod);
#endif
                if (dist>=0.0) {
                    local_hit = p + d*dist;
                    offset = center + axes*local_hit*half_extent-exit_pos;
                    flip = axes;
                    style = code.rgb;
                    detail = photo_detail(size_px);
                    return true;
                }
            }
        }
        if (next_cell>=span) { break; }
        t = next_cell;
    }
    return false;
}
