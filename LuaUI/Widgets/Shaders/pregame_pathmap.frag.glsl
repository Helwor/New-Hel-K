#version 420
#extension GL_ARB_shader_storage_buffer_object : require
//__DEFINES__
//__ENGINEUNIFORMBUFFERDEFS__
#line 9007
layout(std430, binding = 4) buffer SlopeBuffer {
	vec4 slopes[];
};

// uniform float depth_mul;
// uniform float depth_pow;
uniform sampler2D heightmapTex;
uniform sampler2D normmapTex;

uniform float debug_normals;
uniform float debug_pass;
uniform float off_step;
uniform float intensity;
uniform float checker;
uniform float highlight_back;
uniform float water_lava;

uniform float vehpass;
uniform float botpass;
uniform float minslope;
uniform float spiderheight;
uniform float botheight;

const float inv6 = 1 / 1e6;
// uniform float vehpass; 
in DataVS {
	float slope;
	float height;
	vec2  mapuv;
};


out vec4 fragColor;
// const float botpass = 14.5;

float CellSlope(ivec2 c) {
	ivec2 gridSize = ivec2(mapSize.x / 16.0, mapSize.y / 16.0);
	c = clamp(c, ivec2(0), gridSize - 1);
	int i = c.y * gridSize.x + c.x;
	return slopes[i / 4][i % 4];
}


vec4 color = vec4(0.0);
void main() {
    if (checker > 0.0) {
	    if (gl_PrimitiveID % 2 == 0)
	        fragColor = vec4(1.0, 0.0, 0.0, 0.25);
	    else
	        fragColor = vec4(0.0, 1.0, 0.0, 0.25);
	    return;
	}
    if (highlight_back > 0.0 && !gl_FrontFacing){
        fragColor = vec4(0.0, 1.0, 1.0, 0.50); 
        return;
    }
	// if (debug_normals > 0.5) {
	// 	fragColor = vec4(vec3(s / botpass), 1.0);   // contenu du SSBO : noir = plat, blanc = pente >= botpass
	// 	return;
	// }
	if (debug_normals > 0.5) {
		color = texture(normmapTex, mapuv);
	    color.rgb = (color.rgb + vec3(1.0)) / 3;
	    fragColor = color;
		return;
	}
	if (debug_pass > 0.5) {
		float s = slope;
		color = vec4(float(s > vehpass) * 0.4, 0.0, float(s > botpass) * 0.4, 1.0);
		fragColor = color;
		return;
	}

	float s = slope;

	if (s < minslope && height > spiderheight)
		discard;

	float water = 0.0;
	if (water_lava == 0.0)
		water = step(height, spiderheight) * 0.6 + step(height, botheight) * 0.4; // show 2 different water shade where spider can't pass and bots can't pass
	// fragColor.r = step(-16.0, height) * (pow(min(s, vehpass) / vehpass, 3.0));
	color.b = water;
	if (water == 0.0) {
		color.r = step(spiderheight, height) * (pow(min(s, vehpass) / vehpass, 4.0));
		color.b = pow(clamp((s - vehpass) / (botpass - vehpass), 0.0, 1.0), 4.0);
	}

	color.a = 1.0;

	color.rgb *= intensity + water * 0.2;

	fragColor = color;

	// gl_FragDepth = pow(gl_FragCoord.z * (1.0 - s * inv6 ), depth_pow); // sadly costly in performance, need to find something else
}

