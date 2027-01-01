shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert, shadows_disabled;
// 바람에 눕고 플레이어의 발에 밀리는 풀. 뿌리는 땅 색에 묻히고 끝은 밝다.

global uniform vec3 player_spot;

varying float tip;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	tip = UV.y;
	float gust = sin(TIME * 1.7 + root.x * 0.35 + root.z * 0.22) + 0.5 * sin(TIME * 3.9 + root.x * 1.3);
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	p.x += gust * 0.055 * tip * tip;
	p.z += gust * 0.03 * tip * tip;
	vec3 away = p - player_spot;
	away.y = 0.0;
	float near = smoothstep(1.15, 0.2, length(away)) * step(abs(root.y - player_spot.y), 1.2);
	p += normalize(away + vec3(0.001)) * near * 0.4 * tip;
	p.y -= near * 0.22 * tip;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * mix(0.55, 1.45, tip); // 포기마다 받은 색은 sRGB라서 펴서 쓴다
	ROUGHNESS = 1.0;
}
