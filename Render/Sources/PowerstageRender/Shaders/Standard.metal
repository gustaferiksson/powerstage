#define dFdx(value) dfdx(value)
#define dFdy(value) (-dfdy(value))

#if defined(SNOW_GROUND) || defined(SAND_GROUND) || defined(TARMAC_GROUND)
#define GROUND
#endif
#if defined(GRAVEL) || defined(FROST)
#define TRACKS
#endif
#if defined(CLOTHING) || defined(PAINTED)
#define HAS_FIGURE
#endif

struct Material {
  float4 diffuse;
  float4 emissive;
  float2 uvRepeat;
  float2 bumpRepeat;
  float alphaTest;
  float roughness;
  float metalness;
  float clearcoat;
  float clearcoatRoughness;
  float bumpScale;
  /// What the variant needs: mip boost, snow line, ghost opacity, whether paint is seen from inside, or gear, speed, revs and lights.
  float4 variant;
};

struct Draw {
  float4x4 modelMatrix;
  float receivesShadow;
};

struct Instance {
  float4x4 matrix;
  float4 color;
};

struct VertexIn {
  float3 position [[attribute(0)]];
  float3 normal [[attribute(1)]];
#ifdef HAS_UV
  float2 uv [[attribute(2)]];
#endif
#ifdef HAS_COLOR
  float4 color [[attribute(3)]];
#endif
#ifdef GROUND
  float4 road [[attribute(4)]];
#endif
#ifdef CLOTHING
  float4 garment [[attribute(5)]];
#endif
#ifdef TRACKS
  /// Metres from the driving line.
  float track [[attribute(6)]];
#endif
};

// Kept small on purpose: on the tile GPU of the Apple TV every interpolated value of every small triangle costs memory traffic.
struct VertexOut {
  float4 position [[position]];
  half3 normal;
#ifdef HAS_UV
  float2 mapUv;
#ifdef USE_BUMP_MAP
  float2 bumpUv;
#endif
#endif
#if defined(USE_VERTEX_COLOR) || defined(USE_INSTANCING)
  half3 color;
#endif
#ifdef GROUND
  float2 road;
  float2 ground;
#endif
#ifdef TRACKS
  float track;
#endif
#ifdef CLOTHING
  float4 garment;
#endif
#ifdef HAS_FIGURE
  float3 figure;
  float3 outfit [[flat]];
#endif
#ifdef SMOKE
  half fade;
#endif
#ifdef FROSTED_ROCK
  float3 rock;
#endif
};

float3 turnNormal(float4x4 transform, float3 direction) {
  float3x3 turn = float3x3(transform[0].xyz, transform[1].xyz, transform[2].xyz);
  return turn * (direction / float3(dot(turn[0], turn[0]), dot(turn[1], turn[1]), dot(turn[2], turn[2])));
}

vertex VertexOut standardVertex(
  VertexIn in [[stage_in]],
  constant Frame &frame [[buffer(0)]],
  constant Material &material [[buffer(1)]],
  constant Draw &draw [[buffer(2)]]
#ifdef USE_INSTANCING
  , const device Instance *instances [[buffer(3)]], const device uint *visible [[buffer(4)]], uint slot [[instance_id]]
#endif
) {
  VertexOut out;
#ifdef USE_INSTANCING
  uint instance = visible[slot];
#endif
  float3 transformed = in.position;
#ifdef GROUND
  out.road = in.road.xy;
  out.ground = in.road.zw;
#endif
#ifdef TRACKS
  out.track = in.track;
#endif
#ifdef USE_INSTANCING
  float4 place = instances[instance].matrix[3];
  float3 outfit = fract(sin(float3(12.9, 78.2, 37.7) * (place.x * 0.31 + place.z)) * 437.5);
#else
  float4 place = 0.0;
  float3 outfit = 0.0;
#endif
#ifdef CLOTHING
  out.garment = in.garment;
#endif
#ifdef HAS_FIGURE
  out.figure = in.position;
  out.outfit = outfit;
#endif
#ifdef CROWD_FLAG
  float loose = max(0.0, in.position.x - 0.445);
  transformed.z += loose * 0.2 * sin(loose * 7.0 - frame.time * 9.0 + in.position.y * 2.0);
  transformed.y -= loose * loose * 0.14;
#endif
#if (defined(CLOTHING) || defined(CROWD_FLAG)) && defined(USE_INSTANCING)
  float beat = frame.time * (5.0 + 4.0 * outfit.y) + outfit.x * 6.283;
  float raised = smoothstep(0.2, 0.34, abs(in.position.x)) * max(0.0, in.position.y - 1.3);
  float keen = step(0.55, fract(outfit.x * 7.0));
  transformed.x += raised * 0.45 * sin(beat) + in.position.y * 0.025 * sin(beat * 0.31);
  transformed.y += keen * 0.14 * max(0.0, sin(beat * 0.9));
#elif defined(BANNER)
  transformed.z += 0.05 * (0.25 - in.position.x * in.position.x) * 4.0 * sin(in.position.x * 9.0 + in.position.y * 3.0 - frame.time * 5.0);
#elif defined(FEATHER)
  float gust = frame.time * 4.0 + place.x + place.z;
  float slack = max(0.0, in.position.x);
  transformed.z += slack * 0.24 * sin(slack * 5.0 + in.position.y * 1.6 - gust) + in.position.y * in.position.y * 0.012 * sin(gust * 0.4);
#elif defined(PAINTED) && !defined(VAN)
  float ahead = max(0.0, in.position.z - 0.55);
  transformed.y += ahead * 0.16 * sin(frame.time * 0.9 + outfit.x * 6.283);
  transformed.x += ahead * 0.3 * sin(frame.time * 0.6 + outfit.y * 6.283);
#elif defined(SMOKE)
  // The normals carry three random numbers of each puff.
  float3 seed = in.normal;
  float age = fract(seed.x + frame.time * 0.13);
  float turn = seed.y * 6.283 + age * 2.0;
  float2 corner = float2x2(float2(cos(turn), sin(turn)), float2(-sin(turn), cos(turn))) * (in.uv - 0.5) * mix(0.3, 3.2, sqrt(age));
  float3 screenRight = float3(frame.viewMatrix[0][0], frame.viewMatrix[1][0], frame.viewMatrix[2][0]);
  float3 screenUp = float3(frame.viewMatrix[0][1], frame.viewMatrix[1][1], frame.viewMatrix[2][1]);
  float3 drift = float3(age * age * 3.0 + (seed.y - 0.5) * age * 1.4, age * 5.0, (seed.z - 0.5) * age * 1.6);
  transformed = drift + screenRight * corner.x + screenUp * corner.y;
  out.fade = half(smoothstep(0.0, 0.06, age) * pow(1.0 - age, 1.3) * 0.75);
#endif
#ifdef FROSTED_ROCK
  out.rock = in.position;
  transformed += in.normal * 0.03 * smoothstep(0.35, 0.8, in.normal.y);
#endif

  float4 localPosition = float4(transformed, 1.0);
  float3 worldNormal = in.normal;
#ifdef USE_INSTANCING
  localPosition = instances[instance].matrix * localPosition;
  worldNormal = turnNormal(instances[instance].matrix, worldNormal);
#endif
  float4 worldPosition = draw.modelMatrix * localPosition;
  worldNormal = normalize(turnNormal(draw.modelMatrix, worldNormal));

#if defined(USE_VERTEX_COLOR) || defined(USE_INSTANCING)
  out.color = 1.0;
#ifdef USE_VERTEX_COLOR
  out.color *= half3(in.color.rgb);
#endif
#ifdef USE_INSTANCING
  out.color *= half3(instances[instance].color.rgb);
#endif
#endif
#ifdef HAS_UV
  out.mapUv = in.uv * material.uvRepeat;
#ifdef USE_BUMP_MAP
  out.bumpUv = in.uv * material.bumpRepeat;
#endif
#endif

  out.normal = half3((frame.viewMatrix * float4(worldNormal, 0.0)).xyz);
  out.position = frame.projectionMatrix * (frame.viewMatrix * worldPosition);
  return out;
}

// Colours are half precision throughout, directions and the specular lobe are not.
struct Surface {
  half3 diffuse;
  half3 dielectric;
  half3 specular;
  half3 base;
  half metalness;
  float roughness;
};

constexpr sampler environmentSampler(filter::linear, mip_filter::linear);
// For the ground lookups that are blurred or stretched along the road anyway: anisotropy costs 5 ms a frame on an A12 when used for all nine.
constexpr sampler smoothSampler(filter::linear, mip_filter::linear, address::repeat);
constexpr sampler leafSampler(filter::linear, mip_filter::linear);
constexpr sampler shadowSampler(filter::linear, address::clamp_to_edge, compare_func::less_equal);

/// The view position of a pixel, from its place on screen and its depth. The fourth component of a fragment position is 1 / w.
float3 viewPositionAt(constant Frame &frame, float4 position) {
  float depth = 1.0 / position.w;
  return float3((position.xy * frame.pixelToView.xy + frame.pixelToView.zw) * depth, -depth);
}

float3 toWorld(constant Frame &frame, float3 direction) {
  return normalize((float4(direction, 0.0) * frame.viewMatrix).xyz);
}

half3 fresnel(half3 f0, half cosine) {
  return f0 + (1.0h - f0) * exp2((-5.55473h * cosine - 6.98316h) * cosine);
}

float specularLobe(float3 sunDirection, float3 normal, float3 view, float rough) {
  float alpha = pow(max(rough, 0.045), 2.0);
  float a2 = alpha * alpha;
  float3 halfway = normalize(sunDirection + view);
  float nl = saturate(dot(normal, sunDirection));
  float nv = saturate(dot(normal, view));
  float nh = saturate(dot(normal, halfway));
  float visibility = 0.5 / max(nl * sqrt(a2 + (1.0 - a2) * nv * nv) + nv * sqrt(a2 + (1.0 - a2) * nl * nl), 1e-6);
  float spread = nh * nh * (a2 - 1.0) + 1.0;
  return nl * visibility * a2 / (PI * spread * spread);
}

half2 splitSum(half rough, half nv) {
  half4 r = rough * half4(-1.0, -0.0275, -0.572, 0.022) + half4(1.0, 0.0425, 1.04, -0.04);
  half a = min(r.x * r.x, exp2(-9.28h * nv)) * r.x + r.y;
  return half2(-1.04, 1.04) * a + r.zw;
}

half3 scatter(half2 fab, half3 f0) {
  half3 single = f0 * fab.x + fab.y;
  half missing = 1.0h - fab.x - fab.y;
  half3 average = f0 + (1.0h - f0) / 21.0h;
  return single + single * average / (1.0h - missing * average) * missing;
}

half3 reflectedSky(constant Frame &frame, texturecube<half> environment, float3 normal, float3 view, float rough) {
  float3 direction = normalize(mix(reflect(-view, normal), normal, pow(rough, 4.0)));
  return environment.sample(environmentSampler, toWorld(frame, direction), level(rough * 5.0)).rgb * half(frame.environmentIntensity);
}

#ifdef CABIN
half softSunlight(constant Frame &frame, depth2d<float> shadowMap, float3 coord, float2 pixel) {
  float turn = fract(52.9829189 * fract(dot(pixel, float2(0.06711056, 0.00583715)))) * 2.0 * PI;
  half lit = 0.0;
  for (int tap = 0; tap < 10; tap++) {
    float angle = float(tap) * 2.399963 + turn;
    float2 offset = float2(cos(angle), sin(angle)) * sqrt((float(tap) + 0.5) / 10.0) * frame.shadowTexel * 2.6;
    lit += half(shadowMap.sample_compare(shadowSampler, coord.xy + offset, coord.z + frame.shadowBias));
  }
  return lit / 10.0h;
}
#endif

half sunlight(constant Frame &frame, depth2d<float> shadowMap, float3 coord, float2 pixel) {
  coord.z += frame.shadowBias;
  if (any(coord.xy < 0.0) || any(coord > 1.0)) return 1.0;
#ifdef FOLIAGE
  return half(shadowMap.sample_compare(shadowSampler, coord.xy, coord.z));
#endif
  float turn = fract(52.9829189 * fract(dot(pixel, float2(0.06711056, 0.00583715)))) * 2.0 * PI;
  half lit = 0.0;
  for (int tap = 0; tap < 5; tap++) {
    float angle = float(tap) * 2.399963 + turn;
    float2 offset = float2(cos(angle), sin(angle)) * sqrt((float(tap) + 0.5) / 5.0) * frame.shadowTexel;
    lit += half(shadowMap.sample_compare(shadowSampler, coord.xy + offset, coord.z));
  }
  return lit / 5.0h;
}

#ifdef USE_NORMAL_MAP
float3 withNormalMap(float3 normal, float facing, float3 toEye, float2 uv, float3 texel) {
  float3 acrossX = dFdx(-toEye);
  float3 acrossY = dFdy(-toEye);
  float2 uvX = dFdx(uv);
  float2 uvY = dFdy(uv);
  float3 tangent = cross(acrossY, normal) * uvX.x + cross(normal, acrossX) * uvY.x;
  float3 bitangent = cross(acrossY, normal) * uvX.y + cross(normal, acrossX) * uvY.y;
  float longest = max(dot(tangent, tangent), dot(bitangent, bitangent));
  float scale = longest == 0.0 ? 0.0 : rsqrt(longest) * facing;
  float3 detail = texel * 2.0 - 1.0;
  return normalize(float3x3(tangent * scale, bitangent * scale, normal) * detail);
}
#endif

#ifdef USE_BUMP_MAP
float3 withBumpMap(float3 normal, float facing, float3 toEye, float2 uv, float bumpScale, texture2d<half> bumpMap, sampler bumpSampler) {
  float height = bumpMap.sample(bumpSampler, uv).x;
  float riseX = (bumpMap.sample(bumpSampler, uv + dFdx(uv)).x - height) * bumpScale;
  float riseY = (bumpMap.sample(bumpSampler, uv + dFdy(uv)).x - height) * bumpScale;
  float3 acrossX = normalize(dFdx(-toEye));
  float3 acrossY = normalize(dFdy(-toEye));
  float3 r1 = cross(acrossY, normal);
  float3 r2 = cross(normal, acrossX);
  float area = dot(acrossX, r1) * facing;
  return normalize(abs(area) * normal - sign(area) * (riseX * r1 + riseY * r2));
}
#endif

#ifdef COCKPIT_DISPLAY
float digitAt(texture2d<half> map, float2 uv, float2 change, float2 corner, float2 size, float digit) {
  float2 cell = (uv - corner) / size;
  float2 texels = change / size * float2(64.0, 96.0);
  if (any(cell < 0.0) || any(cell > 1.0)) return 0.0;
  return map.sample(leafSampler, float2((digit + cell.x) / 10.0, cell.y), level(log2(max(1.0, max(texels.x, texels.y))))).r;
}

float numberAt(texture2d<half> map, float2 uv, float2 change, float2 corner, float2 size, float value) {
  float ink = 0.0;
  for (int place = 0; place < 4; place++) {
    float unit = pow(10.0, float(place));
    if (place > 0 && value < unit) break;
    float digit = floor(value / unit + 0.001);
    ink += digitAt(map, uv, change, corner - float2(size.x * float(place), 0.0), size, digit - 10.0 * floor(digit / 10.0));
  }
  return ink;
}
#endif

/// The mod of GLSL, which fmod is not below zero.
float floorMod(float value, float step) { return value - step * floor(value / step); }

float3 hash3(float2 p) {
  float3 q = float3(dot(p, float2(127.1, 311.7)), dot(p, float2(269.5, 183.3)), dot(p, float2(419.2, 371.9)));
  return fract(sin(q) * 43758.5453);
}

fragment half4 standardFragment(
  VertexOut in [[stage_in]],
  bool isFront [[front_facing]],
  constant Frame &frame [[buffer(0)]],
  constant Material &material [[buffer(1)]],
  constant Draw &draw [[buffer(2)]],
  texturecube<half> environment [[texture(0)]],
  depth2d<float> shadowMap [[texture(1)]]
#ifdef NIGHT
  , constant Night &night [[buffer(3)]]
#endif
#ifdef USE_MAP
  , texture2d<half> map [[texture(2)]], sampler mapSampler [[sampler(2)]]
#endif
#ifdef USE_NORMAL_MAP
  , texture2d<half> normalMap [[texture(3)]], sampler normalSampler [[sampler(3)]]
#endif
#ifdef USE_ROUGHNESS_MAP
  , texture2d<half> roughnessMap [[texture(4)]], sampler roughnessSampler [[sampler(4)]]
#endif
#ifdef USE_BUMP_MAP
  , texture2d<half> bumpMap [[texture(5)]], sampler bumpSampler [[sampler(5)]]
#endif
#ifdef USE_EMISSIVE_MAP
  , texture2d<half> emissiveMap [[texture(6)]], sampler emissiveSampler [[sampler(6)]]
#endif
#ifdef GROUND
  , texture2d<half> groundColor [[texture(7)]], texture2d<half> groundNormal [[texture(8)]], sampler groundSampler [[sampler(7)]]
#endif
#ifdef TARMAC_GROUND
  , texture2d<half> grassColor [[texture(9)]], texture2d<half> grassNormal [[texture(10)]]
#endif
) {
  float3 sunDirection = frame.sunDirection.xyz;
  half4 diffuseColor = half4(material.diffuse);
  // From the camera's place in view space: the opposite of the view position, as in the browser version.
  float3 toEye = -viewPositionAt(frame, in.position);
  float3 unitNormal = normalize(float3(in.normal));
  float3 bend = max(abs(dFdx(unitNormal)), abs(dFdy(unitNormal)));
  float curvature = max(max(bend.x, bend.y), bend.z);
#ifdef HAS_UV
  float2 mapUv = in.mapUv;
#endif
#if defined(USE_VERTEX_COLOR) || defined(USE_INSTANCING)
  half3 vertexColor = in.color;
#else
  half3 vertexColor = 1.0;
#endif

#ifdef GROUND
  float roadOffset = in.road.x;
  float roadAlong = in.road.y;
  float2 ground = in.ground;
  float away = abs(roadOffset);
  half trodden = 0.0;
#endif

#if defined(SNOW_GROUND)
  half wobble = groundColor.sample(smoothSampler, ground / 24.0).r;
  trodden = half(1.0 - smoothstep(3.2, 4.0, away + (wobble - 0.45) * 1.6));
  half streaks = groundColor.sample(smoothSampler, float2(roadOffset / 1.7, roadAlong / 40.0)).r;
  half streaksFine = groundColor.sample(smoothSampler, float2(roadOffset / 0.55, roadAlong / 15.0)).r;
  half iceAmount = trodden * saturate((0.45h - streaks) * 2.2h);
  half3 fine = groundColor.sample(groundSampler, ground / 3.0).rgb;
  half3 broad = groundColor.sample(smoothSampler, ground / 20.0).rgb;
  half grain = (fine.g * 0.6h + broad.g * 0.4h) / 0.42h;
  half3 freshSnow = half3(0.86, 0.89, 0.93) * mix(1.0h, grain, 0.35h);
  half3 roadSnow = half3(0.74, 0.78, 0.84) * mix(1.0h, (streaks + streaksFine) / 0.84h, 0.6h);
  half3 ice = half3(0.36, 0.43, 0.52) * mix(1.0h, streaksFine / 0.42h, 0.7h);
  diffuseColor.rgb = min(mix(mix(freshSnow, roadSnow, trodden), ice, iceAmount * 0.92h), half3(0.95));
#elif defined(SAND_GROUND)
  half wobble = groundColor.sample(smoothSampler, ground / 24.0).g / 0.18h;
  trodden = half(1.0 - smoothstep(3.0, 4.3, away + (wobble - 1.0) * 1.4));
  half3 fine = groundColor.sample(groundSampler, ground / 2.4).rgb;
  half3 broad = groundColor.sample(smoothSampler, ground / 20.0).rgb;
  half grain = (fine.g * 0.6h + broad.g * 0.4h) / 0.18h;
  half streaks = groundColor.sample(smoothSampler, float2(roadOffset / 1.9, roadAlong / 40.0)).g / 0.18h;
  half drifted = trodden * smoothstep(0.95h, 1.35h, streaks * 0.6h + wobble * 0.4h);
  half3 dune = half3(0.62, 0.385, 0.2) * mix(1.0h, grain, 0.35h);
  half3 track = mix(fine, broad, 0.35h) * half3(0.98, 1.0, 1.08) * mix(1.0h, streaks, 0.5h);
  diffuseColor.rgb = min(mix(dune, mix(track, dune * 0.92h, drifted * 0.7h), trodden), half3(0.9));
#elif defined(TARMAC_GROUND)
  half3 fine = groundColor.sample(groundSampler, ground / 1.4).rgb / 0.19h;
  half middling = groundColor.sample(smoothSampler, ground / 6.1, bias(2.0)).r / 0.19h;
  half broad = groundColor.sample(smoothSampler, ground / 23.0, bias(4.0)).r / 0.19h;
  float ragged = middling - 1.0;
#ifdef GRAVEL
  trodden = half(1.0 - smoothstep(3.2, 4.0, away + ragged * 0.7));
  half streaks = groundColor.sample(smoothSampler, float2(roadOffset / 1.9, roadAlong / 40.0)).r / 0.19h;
  float worn = smoothstep(0.75, 0.2, abs(abs(in.track) - 0.85)) * 0.75;
  half3 roadway = half3(0.36, 0.315, 0.25) * mix(half3(1.0), fine, 0.75h) * mix(1.0h, broad, 0.4h) * mix(1.0h, streaks, 0.45h);
  roadway *= mix(half3(1.0), half3(0.74, 0.68, 0.6), half(worn));
  float grassFrom = 4.4;
#else
  trodden = half(1.0 - smoothstep(3.66, 3.72, away + ragged * 0.16));

  float side = roadOffset < 0.0 ? -1.0 : 1.0;
  float3 dice = hash3(float2(floor(roadAlong / 19.0), side + 3.0));
  float2 reach = float2(0.4 + dice.y * 0.6, 0.5 + dice.z * 2.2);
  float2 inset = reach - abs(float2(roadOffset - side * 1.75, floorMod(roadAlong, 19.0) - 5.0 - dice.x * 9.0));
  float blur = fwidth(away) + 0.006;
  float mended = step(0.72, fract(dice.x * 7.0));
  float patched = mended * smoothstep(0.0, blur, min(inset.x, inset.y));
  float seam = mended * smoothstep(0.02 + blur, 0.01, abs(min(inset.x, inset.y))) * min(1.0, 0.04 / blur);
  half3 roadway = half3(0.128, 0.13, 0.134) * mix(half3(1.0), fine, 0.7h) * mix(1.0h, broad, 0.45h) * mix(1.0h, middling, 0.15h);
  roadway *= half(mix(1.0, 0.7, patched) * mix(1.0, 0.5, seam));

  float dash = step(floorMod(roadAlong, 9.0), 3.0);
  float2 stripes = saturate((float2(0.06, 0.055) - abs(float2(away - 3.4, roadOffset))) / blur + 0.5) * min(1.0, 0.11 / blur);
  float paint = max(stripes.x, stripes.y * dash * (1.0 - patched)) * smoothstep(0.35, 0.75, float(fine.g * 0.5h + middling * 0.5h)) * 0.88;
  roadway = mix(roadway, half3(0.56, 0.56, 0.53), half(paint));
  float dirt = smoothstep(2.7, 3.8, away + ragged * 1.3);
  roadway = mix(roadway, half3(0.2, 0.17, 0.125) * fine, half(dirt * 0.42));
  float grassFrom = 3.85;
#endif

  half3 blades = grassColor.sample(groundSampler, ground / 1.6).rgb;
  half3 tufts = grassColor.sample(smoothSampler, ground / 11.0).rgb;
  half meadow = grassColor.sample(smoothSampler, ground / 60.0).g / 0.155h;
  half3 grass = mix(blades, tufts, 0.4h) * mix(half3(0.6, 0.76, 0.66), half3(0.96, 0.9, 0.78), saturate(meadow * 1.5h - 1.0h));
  half3 gravel = half3(0.25, 0.22, 0.175) * mix(half3(1.0), fine, 1.2h);
  half3 verge = mix(gravel, grass, half(smoothstep(grassFrom, grassFrom + 0.65, away + (float(tufts.g) / 0.155 - 1.0) * 0.7 + ragged)));
#ifdef PASS
  // World space, from the smooth normal: what is too steep for grass is rock.
  float upward = toWorld(frame, unitNormal).y;
  half cliff = half(smoothstep(0.72, 0.62, upward + (float(meadow) - 1.0) * 0.12 + ragged * 0.05) * smoothstep(3.9, 5.0, away));
  half3 rock = half3(0.3, 0.285, 0.26) * mix(half3(1.0), fine, 0.55h) * mix(1.0h, broad, 0.75h) * mix(1.0h, middling, 0.5h);
  verge = mix(verge * half3(0.86, 0.8, 0.72), rock, cliff);
  half woods = vertexColor.b * half(smoothstep(230.0, 430.0, length(toEye)));
  verge = mix(verge, half3(0.022, 0.036, 0.02) * mix(1.0h, meadow, 0.6h), woods * 0.94h);
  float lying = float(vertexColor.r) * 1.5 - 0.35 + (float(middling) - 1.0) * 0.45 + (float(tufts.g) / 0.155 - 1.0) * 0.35;
  half settled = half(smoothstep(0.1, 0.42, lying) * smoothstep(0.62, 0.8, upward)) * (1.0h - woods * 0.7h);
  verge = mix(verge, half3(0.8, 0.84, 0.9) * mix(1.0h, middling, 0.15h), settled);
  half frozen = vertexColor.g * 2.4h;
  half slush = saturate(frozen * (0.55h + 0.75h * (middling * 0.6h + broad * 0.4h)) + half(smoothstep(1.4, 3.2, away)) * min(frozen, 0.6h) - 0.42h * half(smoothstep(0.55, 0.25, abs(away - 1.0))));
  roadway = mix(roadway, half3(0.62, 0.67, 0.73) * mix(1.0h, fine.g, 0.3h), slush * 0.85h);
#endif
#ifdef FROST
  float wheels = smoothstep(0.62, 0.22, abs(abs(in.track) - 0.85));
  float cover = 0.36 + (float(broad) - 1.0) * 1.1 + (float(middling) - 1.0) * 0.7 + smoothstep(1.8, 3.5, away) * 0.55 - wheels * 0.6;
  half packed = half(smoothstep(0.25, 0.8, cover));
  roadway = mix(roadway * mix(1.0h, 0.62h, half(wheels)), half3(0.68, 0.73, 0.8) * mix(1.0h, fine.g, 0.22h), packed * 0.9h);
  verge = half3(0.83, 0.865, 0.915) * mix(1.0h, middling * 0.5h + broad * 0.5h, 0.16h) * mix(1.0h, fine.g, 0.06h);
  trodden = half(1.0 - smoothstep(3.25, 3.85, away + ragged * 0.8));
#endif
  diffuseColor.rgb = mix(verge, roadway, trodden);
#elif defined(FOLIAGE)
  half4 leaf = map.sample(leafSampler, mapUv);
  float2 texels = mapUv * 1024.0;
  float mip = max(0.0, 0.5 * log2(max(dot(dFdx(texels), dFdx(texels)), dot(dFdy(texels), dFdy(texels)))));
  diffuseColor.rgb *= leaf.rgb / max(leaf.a, 0.06h);
  diffuseColor.a = min(1.0h, leaf.a * half(1.0 + mip * material.variant.x));
#elif defined(COCKPIT_DISPLAY)
  float3 screen = float3(0.006, 0.008, 0.011);
  float column = mapUv.x * 12.0;
  float2 texels = fwidth(mapUv);
  if (mapUv.y > 0.84) {
    float spot = 1.0 - smoothstep(0.26, 0.34, length((float2(fract(column), (mapUv.y - 0.84) / 0.16) - 0.5) * float2(1.0, 0.95)));
    float index = floor(column);
    float3 hue = index < 5.0 ? float3(0.05, 1.0, 0.12) : index < 9.0 ? float3(1.0, 0.05, 0.02) : float3(0.08, 0.2, 1.0);
    screen += hue * spot * (index < material.variant.w ? 1.7 : 0.025);
  } else {
    screen += 1.5 * digitAt(map, mapUv, texels, float2(0.385, 0.07), float2(0.23, 0.68), material.variant.x);
    screen += float3(1.2, 1.25, 1.3) * numberAt(map, mapUv, texels, float2(0.855, 0.27), float2(0.1, 0.32), material.variant.y);
    screen += float3(1.3, 0.75, 0.08) * numberAt(map, mapUv, texels, float2(0.265, 0.33), float2(0.075, 0.24), material.variant.z);
    float bar = step(0.12, mapUv.y) * step(mapUv.y, 0.17) * step(abs(abs(mapUv.x - 0.5) - 0.31), 0.145);
    screen += float3(0.1, 0.35, 0.5) * bar;
  }
  diffuseColor.rgb = half3(screen);
#elif defined(BANNER) || defined(FEATHER)
  float farEdge = 1.0;
#ifdef FEATHER
  farEdge = 1.04;
#endif
  diffuseColor *= map.sample(mapSampler, float2(isFront ? mapUv.x : farEdge - mapUv.x, mapUv.y));
#elif defined(USE_MAP)
  diffuseColor *= map.sample(mapSampler, mapUv);
#endif

#ifdef NIGHT
  float shine = material.emissive.w;
#endif
  float gloss = 0.0;
#if defined(PAINT)
  if (!isFront) {
    if (material.variant.x > 0.5) discard_fragment();
    diffuseColor.rgb = 0.006;
  }
#elif defined(GHOST)
  if (diffuseColor.a < 0.5h) discard_fragment();
#elif defined(SMOKE)
  diffuseColor = half4(vertexColor * (0.75h + 0.35h * diffuseColor.a), diffuseColor.a * in.fade);
#elif defined(DESERT_ROCK)
  diffuseColor.rgb = mix(half3(dot(diffuseColor.rgb, half3(0.3, 0.6, 0.1))), diffuseColor.rgb, 0.4h) * half3(1.75, 1.12, 0.74);
#elif defined(MOUNTAIN_ROCK)
  diffuseColor.rgb = mix(half3(dot(diffuseColor.rgb, half3(0.3, 0.6, 0.1))), diffuseColor.rgb, 0.3h) * half3(1.15, 1.13, 1.08);
#elif defined(PAINTED)
  float3 shape = in.figure;
  float3 mood = in.outfit;
  float3 tint = float3(vertexColor);
#if defined(COW)
  float3 seed = shape * float3(1.0, 3.1, 2.7) + mood * 20.0;
  float spots = sin(seed.z + 1.7 * sin(seed.y * 1.3)) + sin(seed.y * 1.1 + 2.1 * sin(seed.z * 0.8 + mood.y * 6.0));
  float3 brown = mix(float3(0.2, 0.07, 0.03), float3(0.33, 0.17, 0.08), mood.x);
  float pale = max(smoothstep(0.35, 0.5, spots), max(smoothstep(0.6, 0.5, shape.y), smoothstep(1.1, 1.16, shape.z)));
  float3 coat = mix(brown, float3(0.6, 0.55, 0.47), pale);
  float udder = smoothstep(0.68, 0.62, shape.y) * step(abs(shape.z + 0.4), 0.2) * step(abs(shape.x), 0.13);
  coat = mix(coat, float3(0.5, 0.27, 0.22), max(smoothstep(1.4, 1.44, shape.z), udder));
  float bone = smoothstep(1.37, 1.4, shape.y) * step(0.9, shape.z);
  float eye = smoothstep(0.03, 0.02, length(shape.yz - float2(1.24, 1.15)));
#ifdef NIGHT
  coat = mix(coat, float3(2.0, 2.4, 1.2), eye);
  shine = eye;
  eye = 0.0;
#endif
  diffuseColor.rgb = half3(mix(mix(coat, float3(0.45, 0.4, 0.3), bone), float3(0.012), max(eye, smoothstep(0.1, 0.08, shape.y))));
#elif defined(CAMEL)
  float3 fur = mix(float3(0.3, 0.17, 0.08), float3(0.47, 0.3, 0.16), mood.x) * (0.75 + 0.3 * smoothstep(0.4, 1.7, shape.y));
  fur *= mix(1.0, 0.72, smoothstep(1.25, 1.05, shape.y) * smoothstep(0.6, 0.9, shape.z));
  float rug = smoothstep(0.42, 0.41, abs(shape.z + 0.05)) * smoothstep(1.27, 1.28, shape.y);
  float bands = fract(abs(shape.z + 0.05) * 6.5);
  float3 cloth = mix(float3(0.3, 0.022, 0.026), float3(0.025, 0.05, 0.13), step(0.5, mood.y));
  cloth = mix(cloth, float3(0.55, 0.36, 0.12), smoothstep(0.78, 0.8, bands) * 0.85);
  cloth = mix(cloth, float3(0.62, 0.56, 0.45), smoothstep(0.4, 0.42, bands) * smoothstep(0.5, 0.48, bands));
  float eye = smoothstep(0.03, 0.02, length(shape.yz - float2(2.045, 1.53)));
#ifdef NIGHT
  fur = mix(fur, float3(2.4, 1.9, 1.0), eye);
  shine = eye;
  eye = 0.0;
#endif
  diffuseColor.rgb = half3(mix(mix(fur, cloth, rug * step(0.35, mood.z)), float3(0.01), eye));
#elif defined(REINDEER)
  float3 coat = mix(float3(0.13, 0.09, 0.065), float3(0.24, 0.19, 0.15), mood.x);
  float pale = max(smoothstep(0.35, 0.6, shape.z) * smoothstep(1.36, 1.2, shape.y) * smoothstep(0.7, 0.85, shape.y), smoothstep(-0.5, -0.57, shape.z) * step(0.7, shape.y));
  coat = mix(coat, float3(0.52, 0.48, 0.43), max(pale, smoothstep(0.78, 0.68, shape.y) * 0.35));
  float bone = smoothstep(1.52, 1.56, shape.y);
  float dark = max(max(smoothstep(1.06, 1.1, shape.z), smoothstep(0.08, 0.07, shape.y)), smoothstep(0.022, 0.014, length(shape.yz - float2(1.42, 0.86))));
  diffuseColor.rgb = half3(mix(mix(coat, float3(0.3, 0.21, 0.14), bone), float3(0.012), dark));
#ifdef NIGHT
  shine = smoothstep(0.03, 0.018, length(shape.yz - float2(1.42, 0.86)));
  diffuseColor.rgb = mix(diffuseColor.rgb, half3(1.6, 2.4, 2.0), half(shine));
#endif
#elif defined(VAN)
  float axle = min(length(shape.yz - float2(0.36, 1.62)), length(shape.yz - float2(0.36, -1.55)));
  float side = step(0.78, abs(shape.x));
  float screen = 0.651 * (shape.y - 1.3) + 0.759 * (shape.z - 2.0);
  float front = step(-0.045, screen) * step(1.38, shape.y) * step(shape.y, 2.12) * step(abs(shape.x), 0.82);
  float cab = side * step(0.85, shape.z) * step(screen, -0.12) * step(1.36, shape.y) * step(shape.y, 2.0);
  float back = step(shape.z, -2.58) * step(1.4, shape.y) * step(shape.y, 1.98) * step(abs(shape.x), 0.76) * step(0.04, abs(shape.x));
  float pane = max(max(front, cab), back);
  float nose = step(2.4, shape.z);
  float grille = nose * step(abs(shape.y - 0.84), 0.12) * step(abs(shape.x), 0.5) * step(0.35, fract(shape.y * 16.0));
  float lamp = nose * step(abs(shape.y - 0.93), 0.1) * step(0.56, abs(shape.x));
  float tail = step(shape.z, -2.5) * step(0.82, abs(shape.x)) * step(abs(shape.y - 1.15), 0.28);
  float trim = max(step(shape.y, 0.42), grille);
  float seam = side * step(0.42, shape.y) * max(step(abs(shape.z - 0.72), 0.008), step(abs(shape.z + 0.5), 0.008));
  float stripe = side * step(abs(shape.y - 1.02 - 0.06 * shape.z), 0.08) * step(shape.z, 0.6);
  float3 body = mix(tint, float3(0.55, 0.015, 0.03), stripe * step(0.5, tint.g));
  body = mix(body, float3(0.02), max(trim, seam));
  body = mix(body, float3(0.75, 0.76, 0.74), lamp);
  body = mix(body, float3(0.4, 0.01, 0.012), tail);
  body = mix(body, float3(0.012, 0.016, 0.02), pane);
  float tyre = step(axle, 0.385) * step(0.69, abs(shape.x));
  float2 hub = shape.yz - float2(0.36, shape.z > 0.0 ? 1.62 : - 1.55);
  float spokes = smoothstep(0.1, 0.2, abs(sin(atan2(hub.x, hub.y) * 2.5))) + smoothstep(0.08, 0.07, axle) + smoothstep(0.19, 0.2, axle);
  body = mix(body, mix(float3(0.014), float3(0.3) * min(1.0, spokes), smoothstep(0.225, 0.215, axle)), tyre);
  gloss = max(max(pane, lamp), 0.55 * (1.0 - trim) * (1.0 - tyre));
#ifdef NIGHT
  shine = max(lamp, tail * 3.0);
#endif
  diffuseColor.rgb = half3(body);
#endif
#elif defined(CLOTHING)
  float4 garment = in.garment;
  float3 figure = in.figure;
  float3 outfit = in.outfit;
  float closest = min(min(min(garment.x, garment.y), min(garment.z, garment.w)), 0.0);
  float4 worn = 1.0 - smoothstep(0.0, 0.004, garment - closest);
  worn /= max(1.0, dot(worn, float4(1.0)));
  float3 wool = 0.5 + 0.5 * cos(6.283 * (outfit.y + float3(0.0, 0.35, 0.62)));
#ifdef WARM
  float3 trousers = mix(mix(float3(0.04, 0.07, 0.14), float3(0.32, 0.25, 0.16), step(0.45, outfit.x)), float3(0.05, 0.05, 0.055), step(0.8, outfit.x));
  float3 hat = mix(float3(0.72, 0.64, 0.5), wool * wool * 0.6, step(0.4, outfit.z));
  float zipShade = 0.0;
#else
  float3 trousers = mix(float3(0.018, 0.02, 0.026), float3(0.05, 0.065, 0.1), outfit.x);
  float band = step(0.5, fract(figure.y * 26.0)) * step(0.5, outfit.z);
  float3 hat = mix(mix(wool * wool * 0.3, float3(0.05), 0.5), float3(0.7), band * 0.8);
  float zipShade = 0.6;
#endif
  float3 skin = mix(float3(0.62, 0.36, 0.26), float3(0.5, 0.27, 0.18), outfit.z);
  skin = mix(skin, float3(0.66, 0.25, 0.2), 0.45 * smoothstep(0.035, 0.0, length(float2(abs(figure.x) - 0.042, figure.y - 1.62))));
  float eye = smoothstep(1.0, 0.6, length(float2((abs(figure.x) - 0.03) / 0.014, (figure.y - 1.655) / 0.007)));
  float mouth = smoothstep(1.0, 0.5, length(float2(figure.x / 0.024, (figure.y - 1.587) / 0.005)));
  skin = mix(skin, float3(0.05, 0.03, 0.03), max(eye * 0.85, mouth * 0.6) * step(0.0, figure.z));
  float zip = smoothstep(0.008, 0.004, abs(figure.x)) * step(0.0, figure.z);
  float3 shell = float3(vertexColor) * (1.0 - zipShade * zip);
  diffuseColor.rgb = half3(shell * worn.x + trousers * worn.y + hat * worn.z + skin * worn.w + 0.022 * max(0.0, 1.0 - worn.x - worn.y - worn.z - worn.w));
#elif !defined(PASS)
  diffuseColor.rgb *= vertexColor;
#endif

#ifdef USE_ALPHA_TEST
#ifdef USE_ALPHA_TO_COVERAGE
  diffuseColor.a = smoothstep(half(material.alphaTest), half(material.alphaTest) + fwidth(diffuseColor.a), diffuseColor.a);
  if (diffuseColor.a == 0.0) {
    discard_fragment();
#ifdef FOLIAGE
    // Without this the lighting still runs, and most of a bough texture is empty.
    return 0.0;
#endif
  }
#else
  if (diffuseColor.a < material.alphaTest) discard_fragment();
#endif
#endif

#ifdef IS_UNLIT
  half3 outgoingLight = diffuseColor.rgb;
#if defined(NIGHT) && defined(SMOKE)
  outgoingLight *= half3(frame.sunColor.rgb) * 0.25h + half3(beamsAt(night, -toEye)) * 0.12h;
#elif defined(NIGHT) && defined(COCKPIT_DISPLAY)
  outgoingLight *= 0.55h;
#endif
#else
  float roughnessFactor = material.roughness;
#ifdef USE_ROUGHNESS_MAP
  roughnessFactor *= roughnessMap.sample(roughnessSampler, mapUv).g;
#endif
#if defined(SNOW_GROUND)
  roughnessFactor = mix(mix(0.9, 0.68, float(trodden)), 0.3, float(iceAmount) * 0.8);
#elif defined(SAND_GROUND)
  roughnessFactor = mix(0.95, 0.86, float(trodden));
#elif defined(TARMAC_GROUND)
  roughnessFactor = mix(0.95, 0.84, float(trodden));
#ifdef FROST
  roughnessFactor = mix(roughnessFactor, 0.42, float(trodden * (1.0h - packed)));
#endif
#ifdef PASS
  roughnessFactor = mix(roughnessFactor, 0.4, float(trodden * slush));
#endif
#endif
  roughnessFactor = mix(roughnessFactor, 0.08, gloss);

  float facing = 1.0;
#ifdef IS_DOUBLE_SIDED
  facing = isFront ? 1.0 : -1.0;
#endif
  float3 smoothNormal = unitNormal * facing;
  float3 normal = smoothNormal;
#if defined(USE_NORMAL_MAP)
  normal = withNormalMap(normal, facing, toEye, mapUv, float3(normalMap.sample(normalSampler, mapUv).xyz));
#elif defined(USE_BUMP_MAP)
  normal = withBumpMap(normal, facing, toEye, in.bumpUv, material.bumpScale, bumpMap, bumpSampler);
#endif

#if defined(SNOW_GROUND)
  float2 bump = (float2(groundNormal.sample(groundSampler, ground / 3.0).xy) - 0.5) * 1.5
    + (float2(groundNormal.sample(smoothSampler, ground / 0.75).xy) - 0.5) * 0.7
    + (float2(groundNormal.sample(smoothSampler, ground / 20.0).xy) - 0.5) * 1.1;
  float2 streakBump = (float2(groundNormal.sample(smoothSampler, float2(roadOffset / 1.1, roadAlong / 11.0)).xy) - 0.5) * float2(2.4, 0.35);
  bump = mix(bump, streakBump + bump * 0.35, float(trodden));
  normal = normalize(normal + (frame.viewMatrix * float4(bump.x, 0.0, bump.y, 0.0)).xyz * 0.62);
#elif defined(SAND_GROUND)
  float2 bump = (float2(groundNormal.sample(groundSampler, ground / 2.4).xy) - 0.5) * 1.3
    + (float2(groundNormal.sample(smoothSampler, ground / 20.0).xy) - 0.5) * 0.8;
  float2 streakBump = (float2(groundNormal.sample(smoothSampler, float2(roadOffset / 1.3, roadAlong / 12.0)).xy) - 0.5) * float2(1.8, 0.4);
  float swirl = groundColor.sample(smoothSampler, ground / 40.0).g * 26.0 + groundColor.sample(smoothSampler, ground / 12.0).g * 7.0;
  float ripple = sin(dot(ground, float2(23.9808, 9.0059)) + swirl);
  float rippleFade = (1.0 - trodden) * (1.0 - smoothstep(7.0, 38.0, length(toEye)));
  bump = mix(bump, streakBump + bump * 0.6, float(trodden)) + float2(0.94, 0.35) * ripple * 0.34 * rippleFade;
  normal = normalize(normal + (frame.viewMatrix * float4(bump.x, 0.0, bump.y, 0.0)).xyz * 0.6);
#elif defined(TARMAC_GROUND)
  float2 grit = (float2(groundNormal.sample(groundSampler, ground / 1.4).xy) - 0.5) * 1.1;
  float2 turf = (float2(grassNormal.sample(groundSampler, ground / 1.6).xy) - 0.5) * 1.2
    + (float2(grassNormal.sample(smoothSampler, ground / 11.0).xy) - 0.5) * 0.9;
#ifdef FROST
  turf *= 0.3;
  grit *= 0.7;
#endif
  float2 bump = mix(turf, grit, float(trodden));
  normal = normalize(normal + (frame.viewMatrix * float4(bump.x, 0.0, bump.y, 0.0)).xyz * 0.6);
#elif defined(FROSTED_ROCK)
  float3 rock = in.rock;
  float3 rockUp = toWorld(frame, normal);
  float3 smoothUp = toWorld(frame, smoothNormal);
  float patchy = map.sample(mapSampler, rock.xz * 1.1 + rock.y * 0.7).g + map.sample(mapSampler, rock.zx * 3.7 + rock.y * 2.1).g * 0.6;
  float settled = mix(smoothUp.y, rockUp.y, 0.4) + (patchy - 0.45) * 0.4;
  float banked = 1.0 - smoothstep(0.0, 0.08, rock.y - material.variant.x + (patchy - 0.45) * 0.1);
  float snow = max(smoothstep(0.42, 0.56, settled), banked * smoothstep(-0.3, 0.3, smoothUp.y));
  float dusting = smoothstep(0.1, 0.5, settled) * 0.3;
  half3 granite = mix(half3(dot(diffuseColor.rgb, half3(0.3, 0.6, 0.1))), diffuseColor.rgb, 0.45h) * 0.9h;
  diffuseColor.rgb = mix(granite, half3(0.84, 0.87, 0.92), half(max(snow, dusting)));
  roughnessFactor = mix(roughnessFactor, 0.9, snow);
  normal = normalize(mix(normal, smoothNormal, snow * 0.75));
#endif

  Surface surface;
  surface.base = diffuseColor.rgb;
  surface.diffuse = diffuseColor.rgb * half(1.0 - material.metalness);
  surface.dielectric = 0.04;
  surface.specular = mix(surface.dielectric, surface.base, half(material.metalness));
  surface.metalness = material.metalness;
  surface.roughness = min(max(roughnessFactor, 0.045) + curvature, 1.0);

  float3 view = normalize(toEye);
  float3 halfway = normalize(sunDirection + view);
  half nv = half(saturate(dot(normal, view)));
  half vh = half(saturate(dot(view, halfway)));
  half2 fab = splitSum(half(surface.roughness), nv);
  float3 shadowCoord = (frame.shadowMatrix * float4(unitNormal * frame.shadowNormalBias - toEye, 1.0)).xyz;
  half lit = draw.receivesShadow < 0.5 ? 1.0h : sunlight(frame, shadowMap, shadowCoord, in.position.xy);
  half3 sun = half3(frame.sunColor.rgb) * lit;

  half3 directDiffuse = sun * half(saturate(dot(normal, sunDirection)) / PI) * surface.diffuse * (1.0h - fresnel(surface.dielectric, vh));
  half3 compensation = 1.0h + surface.specular * (1.0h / (fab.x + fab.y) - 1.0h);
  half3 directSpecular = sun * fresnel(surface.specular, vh) * compensation * half(min(specularLobe(sunDirection, normal, view, surface.roughness), 1000.0));
#ifdef USE_CLEARCOAT
  float coatRoughness = min(max(material.clearcoatRoughness, 0.045) + curvature, 1.0);
  half coatView = half(saturate(dot(smoothNormal, view)));
  half2 coatFab = splitSum(half(coatRoughness), coatView);
  half3 coat = sun * fresnel(0.04h, vh) * half(min(specularLobe(sunDirection, smoothNormal, view, coatRoughness), 1000.0));
#endif
  for (int index = 0; index < frame.lightCount; index++) {
    float3 toLight = frame.lightPosition[index].xyz + toEye;
    float dist2 = dot(toLight, toLight);
    float falloff = saturate(1.0 - dist2 * frame.lightPosition[index].w);
    falloff *= falloff;
    float atten = falloff / (dist2 + 0.35);
    if (atten <= 0.0001) continue;
    float3 lightDir = toLight * rsqrt(max(dist2, 1e-6));
    float3 lightHalf = normalize(lightDir + view);
    half lvh = half(saturate(dot(view, lightHalf)));
    half3 radiance = half3(frame.lightColor[index].rgb) * half(atten) * mix(0.28h, 1.0h, lit);
    directDiffuse += radiance * half(saturate(dot(normal, lightDir)) / PI) * surface.diffuse * (1.0h - fresnel(surface.dielectric, lvh));
    directSpecular += radiance * fresnel(surface.specular, lvh) * compensation * half(min(specularLobe(lightDir, normal, view, surface.roughness), 1000.0));
#ifdef USE_CLEARCOAT
    coat += radiance * fresnel(0.04h, lvh) * half(min(specularLobe(lightDir, smoothNormal, view, coatRoughness), 1000.0));
#endif
  }

  half3 dielectricScatter = scatter(fab, surface.dielectric);
  half3 skylight = environment.sample(environmentSampler, toWorld(frame, normal), level(6.0)).rgb * half(frame.environmentIntensity);
  half3 irradiance = half3(frame.ambientColor.rgb) + half(PI) * skylight;
#ifdef FOLIAGE
  // Rough enough that its reflection of the sky is close to the diffuse one, which saves a lookup on many layers of needles.
  half3 reflected = skylight;
#else
  half3 reflected = reflectedSky(frame, environment, normal, view, surface.roughness);
#endif
  half3 indirectDiffuse = irradiance * surface.diffuse / half(PI) * (1.0h - dielectricScatter);
  half3 indirectSpecular = reflected * mix(dielectricScatter, scatter(fab, surface.base), surface.metalness);

  half3 glow = half3(material.emissive.rgb);
#ifdef USE_EMISSIVE_MAP
  glow *= emissiveMap.sample(emissiveSampler, mapUv).rgb;
#endif
#ifdef NIGHT
  glow *= 5.0h;
#endif
  half3 outgoingLight = directDiffuse + directSpecular + indirectDiffuse + indirectSpecular + glow;

#if defined(NIGHT) && !defined(CABIN)
  float3 beams = beamsAt(night, -toEye);
  float3 toLamps = normalize((night.left.xyz + night.right.xyz) * 0.5 + toEye);
  float3 toTail = normalize(night.tail.xyz + toEye);
  // Part of the light comes in without an angle, or the far road would stay dark under lamps this low.
  half3 thrown = half3(beams * saturate(dot(normal, toLamps) * 0.8 + 0.2) + min(beams, 9.0) * shine + tailLightAt(night, -toEye) * saturate(dot(normal, toTail) * 0.7 + 0.3));
  outgoingLight += thrown * surface.diffuse / half(PI);
#endif

#ifdef USE_CLEARCOAT
  coat += reflectedSky(frame, environment, smoothNormal, view, coatRoughness) * (0.04h * coatFab.x + coatFab.y);
  outgoingLight = outgoingLight * (1.0h - half(material.clearcoat) * fresnel(0.04h, coatView)) + coat * half(material.clearcoat);
#endif

#ifdef SNOW_GROUND
  float nearness = 1.0 - smoothstep(4.0, 26.0, length(toEye));
  if (nearness > 0.0) {
    float3 facet = normalize(hash3(floor(ground * 240.0)) - 0.5 + normal * 0.6);
    float glint = pow(max(dot(facet, halfway), 0.0), 260.0);
    outgoingLight += directDiffuse * half(glint * 22.0 * nearness) * (1.0h - trodden * 0.7h);
#ifdef NIGHT
    float spark = pow(max(dot(facet, normalize(toLamps + view)), 0.0), 260.0);
    outgoingLight += half3(beams) * half(spark * 0.8 * nearness) * (1.0h - trodden * 0.7h);
#endif
  }
#elif defined(CABIN)
  outgoingLight = (directDiffuse + directSpecular) * softSunlight(frame, shadowMap, shadowCoord, in.position.xy) + (indirectDiffuse + indirectSpecular) * 0.75h;
#ifdef NIGHT
  outgoingLight += surface.diffuse * (half(shine) + half3(0.05, 0.035, 0.022));
#endif
#elif defined(GHOST)
  half brightness = dot(outgoingLight, half3(0.2126, 0.7152, 0.0722));
  outgoingLight = mix(outgoingLight, half3(0.23, 0.49, 0.89) * (0.3h + 0.7h * min(brightness, 1.4h)), 0.75h);
  diffuseColor.a = half(material.variant.x * mix(0.6, 1.0, 1.0 - abs(dot(normal, view))));
#endif
#endif

#if !defined(IS_TRANSPARENT) && !defined(USE_ALPHA_TO_COVERAGE)
  diffuseColor.a = 1.0;
#endif
  float depth = toEye.z;
  float fogFactor = 1.0 - exp(-frame.fogDensity * frame.fogDensity * depth * depth);
  float sunward = pow(max(dot(normalize(-toEye), sunDirection), 0.0), 5.0);
  half3 fog = half3(frame.fogColor.rgb * mix(float3(1.0), frame.fogSunTint.rgb, sunward));
  return half4(mix(outgoingLight, fog, half(fogFactor)), diffuseColor.a);
}

struct ShadowOut {
  float4 position [[position]];
#if defined(USE_ALPHA_TEST) && defined(USE_MAP)
  float2 uv;
#endif
};

vertex ShadowOut shadowVertex(
  VertexIn in [[stage_in]],
  constant float4x4 &shadowProjection [[buffer(0)]],
  constant Draw &draw [[buffer(2)]]
#ifdef USE_INSTANCING
  , const device Instance *instances [[buffer(3)]], const device uint *visible [[buffer(4)]], uint slot [[instance_id]]
#endif
) {
  float4 localPosition = float4(in.position, 1.0);
#ifdef USE_INSTANCING
  localPosition = instances[visible[slot]].matrix * localPosition;
#endif
  ShadowOut out;
  out.position = shadowProjection * (draw.modelMatrix * localPosition);
#if defined(USE_ALPHA_TEST) && defined(USE_MAP)
  out.uv = in.uv;
#endif
  return out;
}

#if defined(USE_ALPHA_TEST) && defined(USE_MAP)
fragment void shadowFragment(
  ShadowOut in [[stage_in]],
  constant Material &material [[buffer(1)]],
  texture2d<half> map [[texture(2)]],
  sampler mapSampler [[sampler(2)]]
) {
  if (map.sample(mapSampler, in.uv).a < material.alphaTest) discard_fragment();
}
#endif
