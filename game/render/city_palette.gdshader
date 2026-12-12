shader_type canvas_item;
render_mode unshaded;
uniform sampler2D palette_texture : filter_nearest, repeat_disable;
void fragment() {
    vec4 index_pixel = texture(TEXTURE, UV);
    float index = floor(index_pixel.r * 255.0 + 0.5);
    vec4 color = texture(palette_texture, vec2((index + 0.5) / 16.0, 0.5));
    COLOR = vec4(color.rgb, index_pixel.a);
}
