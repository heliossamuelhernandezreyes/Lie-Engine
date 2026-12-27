shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
void fragment() {
    ALBEDO = COLOR.rgb;
    ROUGHNESS = 0.6;
    METALLIC = 0.0;
}
