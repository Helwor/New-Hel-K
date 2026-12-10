#version 430
#extension GL_ARB_shader_storage_buffer_object : require
//__DEFINES__
//__ENGINEUNIFORMBUFFERDEFS__

#line 9007

layout(local_size_x = 8, local_size_y = 8) in;
layout(std430, binding = 4) buffer Data {
	vec4 slopes[];
};
uniform sampler2D normmapTex;
uniform vec2  invHeightSize;


#line 11021

ivec2 gridSize = ivec2(mapSize.x/16.0, mapSize.y/16.0);


float GetSlopeFromNormal(ivec2 cell) {
	ivec2 texel = ivec2(cell) * 2 + 1;
	vec4 t = texelFetch(normmapTex, texel, 0);
	// vec4 t = textureLod(normmapTex, uv, 0.0);
	float nx = t.r;
	float nz = t.b;
	float ny = sqrt(max(1.0 - nx * nx - nz * nz, 1e-6)); // reconstruit : normale unitaire, sol tourné vers le haut
	return 1.0 - ny;	
}


void main() {
	uvec2 gridPos = gl_GlobalInvocationID.xy;
	if (gridPos.x >= gridSize.x || gridPos.y >= gridSize.y)
		return;
	int ssbo_index = int(gridPos.y) * gridSize.x + int(gridPos.x);
	slopes[ssbo_index/4][ssbo_index%4] = GetSlopeFromNormal(ivec2(gridPos));

}