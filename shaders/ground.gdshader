shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// 풀밭, 길, 절벽을 섞는다. 경계는 흐리지 않고 무늬의 밝기를 따라 뜯긴 듯 갈라지게 한다.

uniform sampler2D ground : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D path : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cliff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 spot;
varying vec3 facing;

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
}

float light_of(vec3 c) {
	return dot(c, vec3(0.3, 0.59, 0.11));
}

void fragment() {
	vec3 g = texture(ground, spot.xz * 0.19).rgb;
	g = mix(g, texture(ground, spot.zx * 0.071 + 0.3).rgb, 0.35); // 반복 무늬가 눈에 띄지 않게 크기를 섞는다
	g *= mix(0.84, 1.14, COLOR.g);
	vec3 p = texture(path, spot.xz * 0.31).rgb;
	float edge = COLOR.r + (light_of(p) - light_of(g)) * 0.35;
	float on = smoothstep(0.44, 0.56, edge);
	vec3 c = mix(g, p, on);
	c *= 1.0 - 0.28 * smoothstep(0.2, 0.46, edge) * (1.0 - on); // 길 가장자리의 그늘
	vec3 n = abs(normalize(facing));
	vec3 rock = (texture(cliff, spot.zy * 0.13).rgb * n.x + texture(cliff, spot.xy * 0.13).rgb * n.z) / max(n.x + n.z, 0.001);
	float steep = smoothstep(0.80, 0.70, normalize(facing).y + (light_of(rock) - 0.45) * 0.18);
	c = mix(c, rock, steep);
	ALBEDO = c * mix(0.8, 1.0, COLOR.b);
	ROUGHNESS = 1.0;
}
