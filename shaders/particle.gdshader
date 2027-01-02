shader_type spatial;
render_mode unshaded, depth_draw_never, blend_premul_alpha, cull_disabled, shadows_disabled, fog_disabled;
// 카메라를 보는 입자. INSTANCE_CUSTOM = (그림 칸, 돌림, 가로 늘임, 빛남)
// 빛남이 1이면 더하기, 0이면 보통으로 섞인다. 한 번에 그려서 순서가 꼬이지 않는다.
// 엔진의 안개는 꺼 둔다. 이 섞기에서는 투명한 곳에도 안개 색이 더해져 네모난 판이 드러난다.

uniform sampler2D sheet : source_color, filter_linear_mipmap;
uniform vec4 fog_color : source_color = vec4(1.0);
uniform float fog_density = 0.0;

varying flat float glow;
varying vec2 local;

void vertex() {
	float cell = floor(INSTANCE_CUSTOM.x + 0.5);
	float turn = INSTANCE_CUSTOM.y;
	glow = INSTANCE_CUSTOM.w;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec2 q = VERTEX.xy * vec2(INSTANCE_CUSTOM.z, 1.0);
	q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * q;
	vec3 p = center + (right * q.x + up * q.y) * size;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	local = UV * 2.0 - 1.0;
	UV = (vec2(mod(cell, 4.0), floor(cell / 4.0)) + UV) / 4.0;
}

void fragment() {
	vec4 t = texture(sheet, UV) * vec4(pow(COLOR.rgb, vec3(2.2)), COLOR.a);
	t.a *= 1.0 - smoothstep(0.78, 1.0, length(local)); // 칸의 네모난 가장자리가 비치지 않게
	t.a *= smoothstep(0.8, 2.6, -VERTEX.z); // 눈앞을 가리는 것은 옅게
	float cover = t.a * (1.0 - glow);
	float haze = 1.0 - exp(-length(VERTEX) * fog_density);
	ALBEDO = mix(t.rgb * t.a * mix(1.0, 1.8, glow), fog_color.rgb * cover, haze); // 안개는 가린 만큼만
	ALPHA = cover;
}
