shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Both the QEM control and the radial reconstruction use the same captured
// linear colors and normals. Only the surface mode displaces the shared cage.
uniform samplerCube pigment : filter_linear_mipmap, repeat_disable;
uniform samplerCube shape_normal : filter_linear_mipmap, repeat_disable;
uniform samplerCube radius_map : filter_linear, repeat_disable;
uniform vec3 half_extent;
uniform bool reconstruct;
varying vec3 direction;
varying mat3 normal_to_view;
varying float tint;

void vertex() {
    if (reconstruct) {
        VERTEX *= textureLod(radius_map, VERTEX / half_extent, 0.0).r;
    }
    direction = VERTEX / half_extent;
    normal_to_view = mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX;
    tint = INSTANCE_CUSTOM.r;
}

void fragment() {
    vec3 scan_normal = texture(shape_normal, direction).rgb * 2.0 - 1.0;
    NORMAL = normalize(normal_to_view * scan_normal);
    ALBEDO = texture(pigment, direction).rgb * tint;
    ROUGHNESS = 0.6;
    METALLIC = 0.0;
}
