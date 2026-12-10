#version 430
#extension GL_ARB_shader_storage_buffer_object : require
//__DEFINES__
//__ENGINEUNIFORMBUFFERDEFS__

#line 9007

layout(local_size_x = 8, local_size_y = 8) in;
layout(std430, binding = 4) buffer Data {
	vec4 slopes[];
};
uniform sampler2D heightmapTex;
uniform sampler2D normmapTex;
uniform vec2  invMapSize;
uniform vec2  mapCenter;
// uniform float resolution;
uniform float off_step;
uniform float texlod;
uniform float force_update;

#line 11021

// const float rootsq = sqrt(2);
// vec2 uvstep = off_step * invMapSize;
ivec2 gridSize = ivec2(mapSize.x/16.0, mapSize.y/16.0);
// const float texlod = 1.0;
vec2 uvstep = off_step * invMapSize;

float GetSlope(vec3 w, vec2 uv) { // old
	float height = max(0.0, w.y);
	float max_slope = 0.0;
	for (int x = -1; x <= 1; x += 2) {
		for (int y = -1; y <= 1; y += 2) {
			float neighbour_height = max(0.0, textureLod(heightmapTex, uv + vec2(float(x), float(y)) * uvstep, texlod).x);
			max_slope = max(abs(height - neighbour_height), max_slope);
		}
	}
	return max_slope;
}

float GetSlopeFromNormal(vec2 uv) {
	vec4 t = textureLod(normmapTex, uv, 0.0);
	float nx = t.r;
	float nz = t.b;
	float ny = sqrt(max(1.0 - nx * nx - nz * nz, 1e-6)); // reconstruit : normale unitaire, sol tourné vers le haut
	return 1.0 - ny;	
	// float tanSlope = sqrt(nx * nx + nz * nz) / ny;
	// return tanSlope;
	// return tanSlope * off_step * rootsq; // même échelle que vos seuils actuels
}


void main() {
	uvec2 gridPos = gl_GlobalInvocationID.xy;
	if (gridPos.x >= gridSize.x || gridPos.y >= gridSize.y)
		return;
	vec3 worldPos = vec3(0.0);
	vec2 xyworld_xyfract = (vec2(gridPos) / vec2(gridSize)) * 2.0 - 1.0;
	worldPos.xz = mapCenter * (1.0 + xyworld_xyfract);
	// worldPos.xz = floor(worldPos.xz / 16.0) * 16.0 + 16.0 * 0.5;
	// worldPos.xz = floor(worldPos.xz / resolution) * resolution + resolution * 0.5;
	vec2 uv = vec2(clamp(worldPos.x, 0.0, mapSize.x - 0.0), clamp(worldPos.z, 0.0, mapSize.y - 0.0)) * invMapSize;
	worldPos.y = textureLod(heightmapTex, uv, texlod).x;
	int ssbo_index = int(gridPos.y) * gridSize.x + int(gridPos.x);
	vec2 uvc = uv + vec2(8.0) * invMapSize; // centre de la case de 16
	slopes[ssbo_index/4][ssbo_index%4] = GetSlopeFromNormal(uvc);
	// slopes[ssbo_index/4][ssbo_index%4] = GetSlopeFromNormal(uv);
	// slopes[ssbo_index/4][ssbo_index%4] = GetSlope(worldPos, uv);

}