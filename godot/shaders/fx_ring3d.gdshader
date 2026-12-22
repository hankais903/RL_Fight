shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// 立體的衝擊環／漩渦環：一片正方形擺在 3D 空間裡（圈面垂直於打擊方向），不面向鏡頭，
// 所以從高角度鏡頭看下去會照實際角度變成正確的橢圓（透視正確）。
// t：0→1 的進度（環從細亮到變寬變淡）；swirl＞0 時環上有一段段旋轉的筆觸，像火焰漩渦
uniform vec4 color : source_color = vec4(1.0, 0.55, 0.15, 1.0);
uniform float t = 0.0;
uniform float swirl = 0.0;
uniform float alpha = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float rad = mix(0.55, 0.92, t);
	float w = mix(0.07, 0.03, t);
	float band = exp(-pow((r - rad) / w, 2.0));
	float strokes = 1.0;
	if (swirl > 0.0) {
		// 三段旋轉的筆觸，頭亮尾淡，跟著進度轉
		float a = fract(ang / 6.2831853 * 3.0 + t * 0.6 + r * 0.8);
		strokes = mix(1.0, smoothstep(0.0, 0.85, a) * (1.0 - smoothstep(0.85, 1.0, a)) * 1.6, swirl);
	}
	float k = band * strokes * (1.0 - t) * alpha;
	vec3 col = mix(color.rgb, vec3(1.0, 0.92, 0.7), smoothstep(0.9, 1.5, band * strokes) * 0.6);
	ALBEDO = col * k * 1.3;
	ALPHA = clamp(k, 0.0, 1.0);
}
