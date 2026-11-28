do -- Hel-K: stand down on games without the files this file needs
	local gameCheck = VFS.Include("LuaUI/Widgets/Include/helk_core/game_check.lua", nil, VFS.RAW_FIRST)
	local skip = gameCheck and gameCheck.Include("LuaUI/Widgets/Shaders/default_tint.lua", gameCheck.ZK)
	if skip then return unpack(skip, 1, skip.n) end
end


return
{
  fragment= [[
  //#define use_normalmapping
  //#define flip_normalmap
  //#define use_shadows
  //#define flipAlpha
  //#define tex1Alpha

    uniform sampler2D textureS3o1;
    uniform sampler2D textureS3o2;
  //   uniform samplerCube specularTex;
  //   uniform samplerCube reflectTex;

  //   uniform vec3 sunDir;
  //   uniform vec3 sunDiffuse;
  //   uniform vec3 sunAmbient;

  // #ifdef use_shadows
  //   uniform sampler2DShadow shadowTex;
  //   uniform float shadowDensity;
  // #endif

    uniform vec4 teamColor;
    uniform float tint;
    // uniform float alphaPass;

  //   varying vec4 vertexWorldPos;
  //   varying vec3 cameraDir;
  //   varying float fogFactor;

  // #ifdef use_normalmapping
  //   uniform sampler2D normalMap;
  //   varying mat3 tbnMatrix;
  // #else
  //   varying vec3 normalv;
  // #endif

  float GetShadowCoeff(vec4 shadowCoors)
  {
     #ifdef use_shadows
     float coeff = shadow2DProj(shadowTex, shadowCoors).r;

     coeff  = (1.0 - coeff);
     coeff *= shadowDensity;
     return (1.0 - coeff);
     #else
     return 1.0;
     #endif
  }

  void main(void)
  {
  // #ifdef use_normalmapping
  //    vec2 tc = gl_TexCoord[0].st;
  //    #ifdef flip_normalmap
  //       tc.t = 1.0 - tc.t;
  //    #endif
  //    vec3 nvTS  = normalize((texture2D(normalMap, tc).xyz - 0.5) * 2.0);
  //    vec3 normal = tbnMatrix * nvTS;
  // #else
  //    vec3 normal = normalize(normalv);
  // #endif

     // vec3 light = max(dot(normal, sunDir), 0.0) * sunDiffuse + sunAmbient;

     vec4 diffuse     = texture2D(textureS3o2, gl_TexCoord[0].st) * teamColor ;
     // diffuse = mix(diffuse*0.1, teamColor, diffuse.g/3);
     // diffuse = teamColor - diffuse.g;
     diffuse =  teamColor * 0.15 + diffuse.g*0.2 + ((1-diffuse.g) * teamColor)*0.2;
     // diffuse = teamColor * (diffuse.g *);
   //   vec4 extraColor  = texture2D(textureS3o1, gl_TexCoord[0].st);
		 // // extraColor =  vec4(0.4,0.4,0.4,0.4);
   //   vec3 reflectDir = reflect(cameraDir, normal);
   //   vec3 specular   = textureCube(specularTex, reflectDir).rgb * extraColor.g * 4.0;
   //   specular = extraColor.g * 4;
   //   vec3 reflection = textureCube(reflectTex,  reflectDir).rgb;

   //   float shadow = GetShadowCoeff(gl_TexCoord[1] + vec4(0.0, 0.0, -0.00005, 0.0));

     // no highlights if in shadow; decrease light to ambient level
     // specular *= shadow;
     // light = mix(sunAmbient, light, shadow);


     // reflection  = mix(light, reflection, extraColor.g); // reflection
     // reflection += (extraColor.rrr) ; // self-illum

     gl_FragColor     = diffuse * tint;
     // gl_FragColor     = teamColor;
     // gl_FragColor.rgb = mix(gl_FragColor.rgb, teamColor.rgb, gl_FragColor.a); // teamcolor
     // gl_FragColor.rgb = gl_FragColor.rgb * reflection + specular;
     // gl_FragColor.rgb *= tint.rgb;

     //gl_FragColor.rgb = mix(gl_Fog.color.rgb, gl_FragColor.rgb, fogFactor); // fog
     // gl_FragColor.a   = extraColor.a * tint.a ;
  }

  ]],
  uniformInt = {
      textureS3o1 = 0,
      textureS3o2 = 1,
      -- shadowTex   = 2,
      -- specularTex = 3,
      -- reflectTex  = 4,
      -- normalMap   = 5,
      -- --detailMap   = 6,
  },
  uniform = {
      -- sunPos = {gl.GetSun("pos")},
      -- sunAmbient = {gl.GetSun("ambient", "unit")},
      -- sunDiffuse = {gl.GetSun("diffuse", "unit")},
      -- shadowDensity = {gl.GetSun("shadowDensity" ,"unit")},
      -- shadowParams  = {gl.GetShadowMapParams()},
  },
  uniformMatrix = {
      -- shadowMatrix = {gl.GetMatrixData("shadow")},
  }
}
