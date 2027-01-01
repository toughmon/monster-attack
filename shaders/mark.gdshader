shader_type spatial;
render_mode unshaded, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
// 땅에 붙는 표시: 위험 예고, 충격파, 그림자, 그을음. 잘게 나눈 판의 높이를 땅에 맞춘다.

global uniform sampler2D terrain_height : filter_linear, repeat_disable;
global uniform vec2 terrain_half;

uniform vec4 color : source_color = vec4(1.0, 0.25, 0.15, 0.6);
uniform int shape = 0; // 0 원, 1 부채꼴, 2 띠, 3 그림
uniform float fill = 1.0; // 예고가 차오르는 정도
uniform float arc = 0.9; // 부채꼴 반각
uniform sampler2D picture : source_color, filter_linear_mipmap;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv = (p.xz + terrain_half + 0.5) / (terrain_half * 2.0 + 1.0);
	p.y = textureLod(terrain_height, uv, 0.0).r + 0.07;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float a = 0.0;
	if (shape == 3) {
		vec4 t = texture(picture, UV);
		ALBEDO = t.rgb * color.rgb;
		ALPHA = t.a * color.a;
	} else {
		float edge = r;
		float inside = step(r, 1.0);
		if (shape == 1) {
			float ang = abs(atan(q.x, -q.y));
			inside *= step(ang, arc);
			edge = max(r, 1.0 - (arc - ang) * r);
		} else if (shape == 2) {
			edge = max(abs(q.x), abs(q.y) * 0.2 + 0.8 * step(0.985, abs(q.y)));
			inside = 1.0;
			r = (1.0 - q.y) * 0.5;
		}
		float line = smoothstep(0.90, 0.95, edge);
		float body = r < fill ? 0.55 : 0.2;
		float front = smoothstep(0.06, 0.0, abs(r - fill)) * 0.6;
		a = inside * clamp(max(line, body + front), 0.0, 1.0);
		ALBEDO = color.rgb * (1.0 + line * 0.5 + front);
		ALPHA = a * color.a;
	}
}
