shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// 打擊火花線：一根細長亮線，沿著實例的 Y 軸拉長（飛行方向）、繞軸轉向鏡頭。
// 頭端（UV.y = 0）白熱、往尾巴變橘再淡掉，兩側柔邊。顏色與透明度用實例顏色（COLOR）帶進來。
// 參考《鐵拳》系打擊的「大量放射火花線」手法，自己用程式畫，不使用任何現成遊戲的圖
uniform vec3 hot : source_color = vec3(1.0, 0.97, 0.85);
uniform float boost = 2.2;

void vertex() {
	vec3 axis = MODEL_MATRIX[1].xyz;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - center);
	center += to_cam * 0.25;     // 有深度測試，稍微往鏡頭挪，命中點在敵人身體表面時不會一半埋進身體
	vec3 side = normalize(cross(axis, to_cam)) * length(MODEL_MATRIX[0].xyz);
	vec3 nrm = normalize(cross(side, axis));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(axis, 0.0), vec4(nrm, 0.0), vec4(center, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float along = 1.0 - UV.y;                 // 1＝頭端
	float across = abs(UV.x - 0.5) * 2.0;
	float body = pow(clamp(1.0 - across, 0.0, 1.0), 1.2);
	float fade = pow(along, 1.3);
	float k = body * fade;
	vec3 col = mix(COLOR.rgb, hot, smoothstep(0.8, 1.0, along) * smoothstep(0.45, 0.0, across));
	ALBEDO = col * k * boost * COLOR.a;
	ALPHA = clamp(k * COLOR.a, 0.0, 1.0);
}
