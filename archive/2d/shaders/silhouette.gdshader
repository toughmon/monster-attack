shader_type canvas_item;
// 아직 얻지 못한 별처럼 윤곽만 남긴다.

uniform vec4 fill : source_color = vec4(0.153, 0.204, 0.373, 1.0);

void fragment() {
	COLOR = vec4(fill.rgb, texture(TEXTURE, UV).a);
}
