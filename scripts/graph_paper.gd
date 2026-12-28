class_name GraphPaper
extends RefCounted
## Builds the graph-paper background shader material.

const SHADER := """
shader_type canvas_item;

uniform vec2 offset = vec2(0.0, 0.0);
uniform float cell_size = 40.0;

void fragment() {
	vec2 uv = (SCREEN_UV * vec2(480.0, 800.0) + offset) / cell_size;
	vec2 grid = abs(fract(uv - 0.5) - 0.5) / fwidth(uv);
	float line = min(grid.x, grid.y);
	float grid_a = 1.0 - min(line, 1.0);

	// bolder line every 5 cells
	vec2 uv5 = uv / 5.0;
	vec2 grid5 = abs(fract(uv5 - 0.5) - 0.5) / fwidth(uv5);
	float line5 = min(grid5.x, grid5.y);
	float grid5_a = 1.0 - min(line5, 1.0);

	vec3 paper = vec3(0.984, 0.972, 0.925);
	// subtle paper grain
	float grain = fract(sin(dot(SCREEN_UV * 921.7, vec2(12.9898, 78.233))) * 43758.5453);
	paper -= grain * 0.015;

	vec3 col = paper;
	col = mix(col, vec3(0.62, 0.74, 0.88), grid_a * 0.35);
	col = mix(col, vec3(0.5, 0.65, 0.83), grid5_a * 0.30);

	// gentle vignette so edges feel like a notebook page
	vec2 d = SCREEN_UV - vec2(0.5);
	float vig = 1.0 - dot(d, d) * 0.55;
	col *= vig;

	COLOR = vec4(col, 1.0);
}
"""


static func make_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADER
	return mat
