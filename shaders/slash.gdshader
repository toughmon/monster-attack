shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 휘두른 자국. progress가 0에서 1로 가며 앞 끝이 훑고 지나가고 꼬리가 사라진다.

uniform vec4 color : source_color = vec4(1.0);
uniform float progress = 0.0;
uniform float sweep = 2.5;

void fragment() {
	float head = 1.0 - pow(1.0 - clamp(progress * 1.7, 0.0, 1.0), 3.0);
	float behind = head - UV.x;
	float tail = smoothstep(0.75, 0.0, behind) * step(0.0, behind);
	float taper = sin(clamp(UV.x, 0.0, 1.0) * PI);
	float edge = smoothstep(1.0 - taper * 0.95, 1.0, UV.y);
	float line = smoothstep(0.86, 0.97, UV.y) * taper;
	float fade = 1.0 - smoothstep(0.45, 1.0, progress);
	ALBEDO = color.rgb * (edge * 1.1 + line * 2.2) * tail * fade * color.a;
}
