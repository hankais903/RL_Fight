shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// 一道火舌（寫實的火）。網格是一片長方片：UV.y 0 是火的根部、1 是火尖，方向由程式擺（順著火飛的方向或往上）。
// 形狀：根部寬、往尖端收，輪廓被往尖端流動的雜訊扭來扭去。
// 顏色照「溫度」分層：最熱的中心黃白 → 橘 → 紅 → 最外面是半透明的黑煙；t 從 0 到 1 是它的一生，越來越冷、從邊緣被蝕掉。
// smoke = 1 是純煙（燒完冒的那一縷）
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float alpha = 1.0;
uniform float smoke = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float v = UV.y;
	float x = (UV.x - 0.5) * 2.0;
	vec2 q = vec2(x * 1.7 + seed * 5.0, v * 2.8 - TIME * 3.2 + seed * 9.0);
	float n = noise(q) * 0.6 + noise(q * 2.3 + 3.0) * 0.4;
	x += (n - 0.5) * 0.9 * (0.25 + v);
	float n2 = noise(q * 1.3 + vec2(7.0, TIME * 1.1));
	float w = 0.95 * smoothstep(0.0, 0.12, v) * (1.0 - pow(v, 2.4));
	float d = abs(x) / max(w, 0.001);
	float heat = (1.0 - d * d) * (1.3 - v * 0.6) + (n - 0.5) * 0.5 + (n2 - 0.5) * 0.35 - t * 1.15;
	heat = mix(heat, min(heat, 0.16), smoke);
	// 火是看得穿的：只有最熱的芯比較實，橘色的部分半透明，紅色的邊緣和火尖很透、看得到後面的人和地面；煙更淡。
	// （試過預乘透明度混色，在這個繪圖模式下整片變白，所以用一般混色、靠透明度分層）
	vec3 col = vec3(0.78, 0.09, 0.01);
	col = mix(col, vec3(1.0, 0.45, 0.05), smoothstep(0.16, 0.48, heat));
	col = mix(col, vec3(1.0, 0.9, 0.58), smoothstep(0.5, 0.95, heat));
	col = mix(col, vec3(0.09, 0.08, 0.075), smoke);
	float edge = 1.0 - smoothstep(0.55, 1.0, abs(UV.x - 0.5) * 2.0);
	float body = smoothstep(-0.2, 0.3, heat);
	float dens = 0.16 + 0.34 * smoothstep(0.15, 0.5, heat) + 0.35 * smoothstep(0.5, 0.95, heat);
	dens = mix(dens, 0.3, smoke);
	ALBEDO = col;
	ALPHA = clamp(body * dens * edge * alpha * (1.0 - smoothstep(0.75, 1.0, t)), 0.0, 1.0);
}
