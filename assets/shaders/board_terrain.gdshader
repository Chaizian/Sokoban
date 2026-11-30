shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 原生体素的表面处理；不改变顶点、格子边界或规则高度。
uniform vec4 top_tint : source_color = vec4(0.59, 0.66, 0.63, 1.0);
uniform vec4 side_tint : source_color = vec4(0.28, 0.37, 0.40, 1.0);
uniform float panel_detail = 1.0;
varying vec3 local_point;
varying vec3 local_normal;

void vertex() {
	local_point = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	float top_face = step(0.5, local_normal.y);
	float edge_distance = 0.485 - max(abs(local_point.x), abs(local_point.z));
	float feather = max(fwidth(edge_distance), 0.001);
	float border = 1.0 - smoothstep(0.018 - feather, 0.018 + feather, edge_distance);
	float inner_edge = 1.0 - smoothstep(0.045 - feather, 0.045 + feather, edge_distance);
	vec3 top_color = top_tint.rgb * mix(1.0, 0.80, border);
	top_color += top_tint.rgb * 0.065 * max(inner_edge - border, 0.0);
	// 安静的压边，不使用高频纹理；目标点与箱顶图标仍是主要信息。
	float inset = smoothstep(0.085 - feather, 0.085 + feather, edge_distance);
	top_color *= 1.0 + inset * 0.035 * panel_detail;
	float side_lift = smoothstep(-0.49, 0.49, local_point.y);
	vec3 side_color = side_tint.rgb * mix(0.72, 1.06, side_lift);
	float cap = smoothstep(0.43, 0.49, local_point.y);
	side_color = mix(side_color, top_tint.rgb * 0.68, cap);
	ALBEDO = mix(side_color, top_color, top_face);
	ROUGHNESS = 0.88;
}
