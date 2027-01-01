#version 330

//_DEFINES__

#line 20000

//_ENGINEUNIFORMBUFFERDEFS__
uniform sampler2D heightmapTex;
uniform sampler2D screenTex;

uniform vec2 viewPos;
uniform float contrast;
uniform float glow;
uniform float negative_mix;

vec3 AdjustContrast(vec3 col, vec3 ground) {
	const vec3 lumaWeights = vec3(0.299, 0.587, 0.114);
	// 0 = distinct enough, 1 = same color as the ground
	float weak = clamp(1.0 - distance(col, ground) / max(contrast, 0.001), 0.0, 1.0);
	float colLum = dot(col, lumaWeights);
	float groundLum = dot(ground, lumaWeights);
	float diff = clamp(1.0 - distance(colLum, groundLum) / max(contrast, 0.001), 0.0, 1.0);
	bool lighten = colLum >= groundLum ? groundLum < 0.75 : groundLum < 0.25;
	lighten = true;
	vec3 alt = lighten ? mix(col, vec3(1.0), 0.55) : col * 0.45;
	return mix(col, alt, (diff*5.0 + weak*2.0)/5.0);
}

in DataVS {
	// flat vec4 ret_color;
	vec4 ret_color;
	// float arcLength;
};

out vec4 fragColor;

void main() {
	// float dark = step(0.5, fract(arcLength / 40.0));
	// fragColor = vec4(ret_color.rgb * mix(1.0, 0.55, dark), ret_color.a); // stipple
	vec3 ground = texelFetch(screenTex, ivec2(gl_FragCoord.xy - viewPos), 0).rgb;
	float a = ret_color.a;
	fragColor = ret_color;
	if (negative_mix > 0.0) { // bunch of testing
		// // fragColor.rgb = ground.rgb - fragColor.rgb * (1 - negative_mix) + negative_mix;
		// // fragColor.rgb = ground.rgb + ret_color.rgb * (a);
		// vec3 mid = (ground + (ret_color.rgb * a) / 2.0);

		// vec3 neg = 1.0 - ground;
		// vec3 normal = ground * (1-a) + (ret_color.rgb * a);
		// vec3 diff = ground - (ret_color.rgb * a);
		// // fragColor.rgb = mix(normal, neg, negative_mix);
		// // fragColor.rgb = ground + neg * negative_mix + ret_color.rgb * a;
		// // fragColor.rgb = mix(ground, neg, negative_mix);
		// vec3 diffgrey = 1.0 - abs(ground - vec3(0.5));
		// vec3 mul = mix(ground, diffgrey, negative_mix);
		// vec3 negative = mix(normal, 1.0 - normal * normal, negative_mix);
		// vec3 negground = (ground) * (1 - negative_mix);
		// // fragColor.rgb = negground;
		// // fragColor.rgb = negative;
		// // fragColor.rgb = normal;
		// fragColor = ret_color;
		// // fragColor.rgb = ground * ret_color.rgb * mul;
		// // fragColor.rgb = neg * negative;
		// // fragColor.rgb = diff;
	}
	if (glow > 0.0)
		// fragColor = vec4(ground * (glow + a) + fragColor.rgb * (glow), 0.0);
		// fragColor = vec4(ground * (1-a) + fragColor.rgb * (glow + a), a);
		fragColor = vec4((ground * 4 * glow) + (fragColor.rgb*2) * (glow + a), (glow + a));
	if (contrast > 0.0)
		fragColor = vec4(AdjustContrast(fragColor.rgb, ground), fragColor.a);
}