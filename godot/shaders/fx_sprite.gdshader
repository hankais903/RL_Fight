shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// 有深度測試：被前面的角色擋住才符合透視（之前一律畫在最上層，特效在敵人背後也會蓋在身上）
// 逐格特效大圖：永遠面向鏡頭，依 frame 顯示大圖裡的第幾格（兩格之間交叉淡化，看起來比較順）
// 素材來源：使用者提供的特效素材包（雲端資料夾），由 tools/fx_atlas.py 拼成大圖
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float cols = 4.0;
uniform float rows = 4.0;
uniform float frames = 16.0;
uniform float frame = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float recolor = 0.0;     // 1＝把原本的顏色換成 tint（保留明暗），例如把紫色閃電換成綠色
uniform float alpha = 1.0;
uniform float boost = 1.0;       // 亮度加成
uniform float cam_push = 0.5;    // 面向鏡頭的特效往鏡頭挪近幾公尺，貼地的下緣才不會插進地面被切掉
uniform float billboard = 1.0;   // 1＝永遠面向鏡頭；0＝照節點的方向擺（例如平貼地面的光圈）；2＝沿節點 Y 軸拉長、繞軸面向鏡頭（光柱）

void vertex() {
	if (billboard > 1.5) {
		// 沿著節點的 Y 軸拉長（光柱方向），繞這個軸轉向鏡頭：像一道橫著打出去的光柱
		vec3 axis = MODEL_MATRIX[1].xyz;
		vec3 center = MODEL_MATRIX[3].xyz;
		vec3 to_cam = normalize(CAMERA_POSITION_WORLD - center);
		center += to_cam * cam_push * 0.5;
		vec3 side = normalize(cross(axis, to_cam)) * length(MODEL_MATRIX[0].xyz);
		vec3 nrm = normalize(cross(side, axis));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(axis, 0.0), vec4(nrm, 0.0), vec4(center, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	} else if (billboard > 0.5) {
	vec3 c1 = MODEL_MATRIX[3].xyz;
	c1 += normalize(CAMERA_POSITION_WORLD - c1) * cam_push;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
		INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz),
		vec4(c1, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

vec4 cell(float f, vec2 uv) {
	f = clamp(floor(f), 0.0, frames - 1.0);
	vec2 c = vec2(mod(f, cols), floor(f / cols));
	return texture(tex, (c + uv) / vec2(cols, rows));
}

void fragment() {
	vec2 uv = clamp(UV, vec2(0.002), vec2(0.998));
	float k = fract(frame);
	vec4 a = mix(cell(frame, uv), cell(frame + 1.0, uv), frame < frames - 1.0 ? k : 0.0);
	vec3 col = a.rgb;
	if (recolor > 0.0) {
		float l = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, mix(tint.rgb * l * 1.6, vec3(1.0), smoothstep(0.75, 1.0, l)), recolor);
	} else {
		col *= tint.rgb;
	}
	ALBEDO = col * boost;
	ALPHA = a.a * alpha * tint.a;
}
