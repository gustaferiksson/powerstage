import type { StandardMaterial } from './material';

const placeVertex = `
  vec4 localPosition = vec4( transformed, 1.0 );
  #ifdef USE_INSTANCING
    localPosition = instanceMatrix * localPosition;
  #endif
  vec4 worldPosition = modelMatrix * localPosition;`;

const definesFor = (material: StandardMaterial, isInstanced: boolean) => {
  const flags = {
    USE_INSTANCING: isInstanced,
    USE_VERTEX_COLOR: material.hasVertexColors,
    USE_MAP: material.map !== null,
    USE_NORMAL_MAP: material.normalMap !== null,
    USE_ROUGHNESS_MAP: material.roughnessMap !== null,
    USE_BUMP_MAP: material.bumpMap !== null,
    USE_EMISSIVE_MAP: material.emissiveMap !== null,
    USE_CLEARCOAT: material.clearcoat > 0,
    USE_ALPHA_TEST: material.alphaTest > 0,
    USE_ALPHA_TO_COVERAGE: material.hasAlphaToCoverage,
    IS_DOUBLE_SIDED: material.isDoubleSided,
    IS_TRANSPARENT: material.isTransparent,
    IS_UNLIT: material.isUnlit,
  };
  return Object.entries(flags)
    .filter(([, isOn]) => isOn)
    .map(([name]) => `#define ${name}\n`)
    .join('');
};

export const writeStandardShader = (material: StandardMaterial, isInstanced: boolean) => {
  const { hooks } = material;
  const defines = definesFor(material, isInstanced);

  const vertex = `${defines}
    attribute vec3 position;
    attribute vec3 normal;
    attribute vec2 uv;
    #ifdef USE_VERTEX_COLOR
      attribute vec3 color;
    #endif
    #ifdef USE_INSTANCING
      attribute mat4 instanceMatrix;
      attribute vec3 instanceColor;
    #endif
    uniform mat4 modelMatrix;
    uniform mat4 viewMatrix;
    uniform mat4 projectionMatrix;
    uniform mat4 shadowMatrix;
    uniform float shadowNormalBias;
    uniform vec2 uvRepeat;
    uniform vec2 bumpRepeat;
    varying vec2 vMapUv;
    varying vec2 vBumpUv;
    varying vec3 vColor;
    varying vec3 vNormal;
    varying vec3 vViewPosition;
    varying vec3 vFogDirection;
    varying vec3 vShadowCoord;
    ${hooks.vertexDeclarations ?? ''}

    vec3 turnNormal( mat4 matrix, vec3 direction ) {
      mat3 turn = mat3( matrix );
      return turn * ( direction / vec3( dot( turn[ 0 ], turn[ 0 ] ), dot( turn[ 1 ], turn[ 1 ] ), dot( turn[ 2 ], turn[ 2 ] ) ) );
    }

    void main() {
      vec3 transformed = position;
      ${hooks.vertex ?? ''}
      ${placeVertex}
      vec3 worldNormal = normal;
      vColor = vec3( 1.0 );
      #ifdef USE_VERTEX_COLOR
        vColor *= color;
      #endif
      #ifdef USE_INSTANCING
        vColor *= instanceColor;
        worldNormal = turnNormal( instanceMatrix, worldNormal );
      #endif
      worldNormal = normalize( turnNormal( modelMatrix, worldNormal ) );
      vec4 viewPosition = viewMatrix * worldPosition;
      vMapUv = uv * uvRepeat;
      vBumpUv = uv * bumpRepeat;
      vNormal = mat3( viewMatrix ) * worldNormal;
      vViewPosition = - viewPosition.xyz;
      vFogDirection = transpose( mat3( viewMatrix ) ) * viewPosition.xyz;
      vShadowCoord = ( shadowMatrix * ( worldPosition + vec4( worldNormal * shadowNormalBias, 0.0 ) ) ).xyz;
      gl_Position = projectionMatrix * viewPosition;
    }`;

  const fragment = `${defines}
    #define PI 3.141592653589793
    uniform mat4 viewMatrix;
    uniform vec3 diffuse;
    uniform float opacity;
    uniform float alphaTest;
    uniform float roughness;
    uniform float metalness;
    uniform float clearcoat;
    uniform float clearcoatRoughness;
    uniform vec3 emissive;
    uniform sampler2D map;
    uniform sampler2D normalMap;
    uniform sampler2D roughnessMap;
    uniform sampler2D bumpMap;
    uniform sampler2D emissiveMap;
    uniform float bumpScale;
    uniform samplerCube environment;
    uniform float environmentIntensity;
    uniform sampler2DShadow shadowMap;
    uniform float shadowBias;
    uniform float shadowTexel;
    uniform float receivesShadow;
    uniform vec3 sunDirection;
    uniform vec3 sunColor;
    uniform vec3 ambientColor;
    uniform vec3 fogColor;
    uniform vec3 fogSunTint;
    uniform float fogDensity;
    varying vec2 vMapUv;
    varying vec2 vBumpUv;
    varying vec3 vColor;
    varying vec3 vNormal;
    varying vec3 vViewPosition;
    varying vec3 vFogDirection;
    varying vec3 vShadowCoord;

    struct Surface {
      vec3 diffuse;
      vec3 dielectric;
      vec3 specular;
      vec3 base;
      float metalness;
      float roughness;
    };

    vec3 toWorld( vec3 direction ) {
      return normalize( ( vec4( direction, 0.0 ) * viewMatrix ).xyz );
    }

    vec3 fresnel( vec3 f0, float cosine ) {
      return f0 + ( 1.0 - f0 ) * exp2( ( - 5.55473 * cosine - 6.98316 ) * cosine );
    }

    float specularLobe( vec3 normal, vec3 view, float rough ) {
      float alpha = pow( max( rough, 0.045 ), 2.0 );
      float a2 = alpha * alpha;
      vec3 halfway = normalize( sunDirection + view );
      float nl = clamp( dot( normal, sunDirection ), 0.0, 1.0 );
      float nv = clamp( dot( normal, view ), 0.0, 1.0 );
      float nh = clamp( dot( normal, halfway ), 0.0, 1.0 );
      float visibility = 0.5 / max( nl * sqrt( a2 + ( 1.0 - a2 ) * nv * nv ) + nv * sqrt( a2 + ( 1.0 - a2 ) * nl * nl ), 1e-6 );
      float spread = nh * nh * ( a2 - 1.0 ) + 1.0;
      return nl * visibility * a2 / ( PI * spread * spread );
    }

    vec2 splitSum( float rough, float nv ) {
      vec4 r = rough * vec4( - 1.0, - 0.0275, - 0.572, 0.022 ) + vec4( 1.0, 0.0425, 1.04, - 0.04 );
      float a = min( r.x * r.x, exp2( - 9.28 * nv ) ) * r.x + r.y;
      return vec2( - 1.04, 1.04 ) * a + r.zw;
    }

    vec3 scatter( vec2 fab, vec3 f0 ) {
      vec3 single = f0 * fab.x + fab.y;
      float missing = 1.0 - fab.x - fab.y;
      vec3 average = f0 + ( 1.0 - f0 ) / 21.0;
      return single + single * average / ( 1.0 - missing * average ) * missing;
    }

    vec3 reflectedSky( vec3 normal, vec3 view, float rough ) {
      vec3 direction = normalize( mix( reflect( - view, normal ), normal, pow( rough, 4.0 ) ) );
      return textureLod( environment, toWorld( direction ), rough * 5.0 ).rgb * environmentIntensity;
    }

    float sunlight() {
      if ( receivesShadow < 0.5 ) return 1.0;
      vec3 coord = vShadowCoord;
      coord.z += shadowBias;
      if ( any( lessThan( coord.xy, vec2( 0.0 ) ) ) || any( greaterThan( coord, vec3( 1.0 ) ) ) ) return 1.0;
      float turn = fract( 52.9829189 * fract( dot( gl_FragCoord.xy, vec2( 0.06711056, 0.00583715 ) ) ) ) * 2.0 * PI;
      float lit = 0.0;
      for ( int tap = 0; tap < 5; tap ++ ) {
        float angle = float( tap ) * 2.399963 + turn;
        vec2 offset = vec2( cos( angle ), sin( angle ) ) * sqrt( ( float( tap ) + 0.5 ) / 5.0 ) * shadowTexel;
        lit += texture( shadowMap, vec3( coord.xy + offset, coord.z ) );
      }
      return lit / 5.0;
    }

    vec3 withNormalMap( vec3 normal, float facing ) {
      vec3 acrossX = dFdx( - vViewPosition );
      vec3 acrossY = dFdy( - vViewPosition );
      vec2 uvX = dFdx( vMapUv );
      vec2 uvY = dFdy( vMapUv );
      vec3 tangent = cross( acrossY, normal ) * uvX.x + cross( normal, acrossX ) * uvY.x;
      vec3 bitangent = cross( acrossY, normal ) * uvX.y + cross( normal, acrossX ) * uvY.y;
      float longest = max( dot( tangent, tangent ), dot( bitangent, bitangent ) );
      float scale = longest == 0.0 ? 0.0 : inversesqrt( longest ) * facing;
      vec3 detail = texture( normalMap, vMapUv ).xyz * 2.0 - 1.0;
      return normalize( mat3( tangent * scale, bitangent * scale, normal ) * detail );
    }

    vec3 withBumpMap( vec3 normal, float facing ) {
      float height = texture( bumpMap, vBumpUv ).x;
      float riseX = ( texture( bumpMap, vBumpUv + dFdx( vBumpUv ) ).x - height ) * bumpScale;
      float riseY = ( texture( bumpMap, vBumpUv + dFdy( vBumpUv ) ).x - height ) * bumpScale;
      vec3 acrossX = normalize( dFdx( - vViewPosition ) );
      vec3 acrossY = normalize( dFdy( - vViewPosition ) );
      vec3 r1 = cross( acrossY, normal );
      vec3 r2 = cross( normal, acrossX );
      float area = dot( acrossX, r1 ) * facing;
      return normalize( abs( area ) * normal - sign( area ) * ( riseX * r1 + riseY * r2 ) );
    }
    ${hooks.declarations ?? ''}

    void main() {
      vec4 diffuseColor = vec4( diffuse, opacity );
      ${hooks.albedo ?? `
        #ifdef USE_MAP
          diffuseColor *= texture( map, vMapUv );
        #endif`}
      ${hooks.tint ?? 'diffuseColor.rgb *= vColor;'}

      #ifdef USE_ALPHA_TEST
        #ifdef USE_ALPHA_TO_COVERAGE
          diffuseColor.a = smoothstep( alphaTest, alphaTest + fwidth( diffuseColor.a ), diffuseColor.a );
          if ( diffuseColor.a == 0.0 ) discard;
        #else
          if ( diffuseColor.a < alphaTest ) discard;
        #endif
      #endif

      #ifdef IS_UNLIT
        vec3 outgoingLight = diffuseColor.rgb;
      #else
        float roughnessFactor = roughness;
        #ifdef USE_ROUGHNESS_MAP
          roughnessFactor *= texture( roughnessMap, vMapUv ).g;
        #endif
        ${hooks.roughness ?? ''}

        float facing = 1.0;
        #ifdef IS_DOUBLE_SIDED
          facing = gl_FrontFacing ? 1.0 : - 1.0;
        #endif
        vec3 smoothNormal = normalize( vNormal ) * facing;
        vec3 normal = smoothNormal;
        #ifdef USE_NORMAL_MAP
          normal = withNormalMap( normal, facing );
        #elif defined( USE_BUMP_MAP )
          normal = withBumpMap( normal, facing );
        #endif
        ${hooks.normal ?? ''}

        vec3 bend = max( abs( dFdx( smoothNormal ) ), abs( dFdy( smoothNormal ) ) );
        float curvature = max( max( bend.x, bend.y ), bend.z );
        Surface surface;
        surface.base = diffuseColor.rgb;
        surface.diffuse = diffuseColor.rgb * ( 1.0 - metalness );
        surface.dielectric = vec3( 0.04 );
        surface.specular = mix( surface.dielectric, surface.base, metalness );
        surface.metalness = metalness;
        surface.roughness = min( max( roughnessFactor, 0.045 ) + curvature, 1.0 );

        vec3 view = normalize( vViewPosition );
        vec3 halfway = normalize( sunDirection + view );
        float nv = clamp( dot( normal, view ), 0.0, 1.0 );
        float vh = clamp( dot( view, halfway ), 0.0, 1.0 );
        vec2 fab = splitSum( surface.roughness, nv );
        vec3 sun = sunColor * sunlight();

        vec3 directDiffuse = sun * clamp( dot( normal, sunDirection ), 0.0, 1.0 ) * surface.diffuse / PI * ( 1.0 - fresnel( surface.dielectric, vh ) );
        vec3 compensation = 1.0 + surface.specular * ( 1.0 / ( fab.x + fab.y ) - 1.0 );
        vec3 directSpecular = sun * fresnel( surface.specular, vh ) * specularLobe( normal, view, surface.roughness ) * compensation;

        vec3 dielectricScatter = scatter( fab, surface.dielectric );
        vec3 irradiance = ambientColor + PI * textureLod( environment, toWorld( normal ), 6.0 ).rgb * environmentIntensity;
        vec3 indirectDiffuse = irradiance * surface.diffuse / PI * ( 1.0 - dielectricScatter );
        vec3 indirectSpecular = reflectedSky( normal, view, surface.roughness ) * mix( dielectricScatter, scatter( fab, surface.base ), surface.metalness );

        vec3 glow = emissive;
        #ifdef USE_EMISSIVE_MAP
          glow *= texture( emissiveMap, vMapUv ).rgb;
        #endif
        vec3 outgoingLight = directDiffuse + directSpecular + indirectDiffuse + indirectSpecular + glow;

        #ifdef USE_CLEARCOAT
          float coatRoughness = min( max( clearcoatRoughness, 0.045 ) + curvature, 1.0 );
          float coatView = clamp( dot( smoothNormal, view ), 0.0, 1.0 );
          vec2 coatFab = splitSum( coatRoughness, coatView );
          vec3 coat = sun * fresnel( vec3( 0.04 ), vh ) * specularLobe( smoothNormal, view, coatRoughness );
          coat += reflectedSky( smoothNormal, view, coatRoughness ) * ( 0.04 * coatFab.x + coatFab.y );
          outgoingLight = outgoingLight * ( 1.0 - clearcoat * fresnel( vec3( 0.04 ), coatView ) ) + coat * clearcoat;
        #endif
        ${hooks.light ?? ''}
      #endif

      #if ! defined( IS_TRANSPARENT ) && ! defined( USE_ALPHA_TO_COVERAGE )
        diffuseColor.a = 1.0;
      #endif
      float depth = vViewPosition.z;
      float fogFactor = 1.0 - exp( - fogDensity * fogDensity * depth * depth );
      float sunward = pow( max( dot( normalize( vFogDirection ), toWorld( sunDirection ) ), 0.0 ), 5.0 );
      gl_FragColor = vec4( mix( outgoingLight, fogColor * mix( vec3( 1.0 ), fogSunTint, sunward ), fogFactor ), diffuseColor.a );
    }`;

  return { vertex, fragment };
};

export const writeShadowShader = (material: StandardMaterial, isInstanced: boolean) => {
  const defines = definesFor(material, isInstanced);
  const vertex = `${defines}
    attribute vec3 position;
    attribute vec2 uv;
    #ifdef USE_INSTANCING
      attribute mat4 instanceMatrix;
    #endif
    uniform mat4 modelMatrix;
    uniform mat4 shadowProjection;
    varying vec2 vUv;
    void main() {
      vec3 transformed = position;
      ${placeVertex}
      vUv = uv;
      gl_Position = shadowProjection * worldPosition;
    }`;
  const fragment = `${defines}
    uniform sampler2D map;
    uniform float alphaTest;
    varying vec2 vUv;
    void main() {
      #if defined( USE_ALPHA_TEST ) && defined( USE_MAP )
        if ( texture( map, vUv ).a < alphaTest ) discard;
      #endif
      gl_FragColor = vec4( 1.0 );
    }`;
  return { vertex, fragment };
};
