struct FilterStep {
  float3x3 face;
  float roughness;
  float isDiffuse;
  float rotation;
};

constant int FILTER_SAMPLES = 256;

fragment float4 filterFragment(FullscreenOut in [[stage_in]], constant FilterStep &options [[buffer(0)]], texture2d<float> panorama [[texture(0)]]) {
  float3 normal = normalize(options.face * float3(in.uv * 2.0 - 1.0, 1.0));
  if (options.roughness == 0.0) return float4(panoramaAt(panorama, options.rotation, normal, 0.0), 1.0);

  bool isDiffuse = options.isDiffuse > 0.5;
  float3 side = normalize(cross(abs(normal.y) < 0.99 ? float3(0.0, 1.0, 0.0) : float3(1.0, 0.0, 0.0), normal));
  float3 over = cross(normal, side);
  float2 size = float2(panorama.get_width(), panorama.get_height());
  float a2 = pow(options.roughness, 4.0);
  float4 sum = 0.0;
  for (int index = 0; index < FILTER_SAMPLES; index++) {
    float height = (float(index) + 0.5) / float(FILTER_SAMPLES);
    float turn = float(reverse_bits(uint(index))) * 2.3283064365386963e-10 * 2.0 * PI;
    float cosine = isDiffuse ? sqrt(1.0 - height) : sqrt((1.0 - height) / (1.0 + (a2 - 1.0) * height));
    float sine = sqrt(1.0 - cosine * cosine);
    float3 sampled = side * cos(turn) * sine + over * sin(turn) * sine + normal * cosine;
    float3 light = isDiffuse ? sampled : reflect(-normal, sampled);
    float weight = isDiffuse ? 1.0 : max(dot(normal, light), 0.0);
    if (weight <= 0.0) continue;
    float spread = cosine * cosine * (a2 - 1.0) + 1.0;
    float density = isDiffuse ? cosine / PI : a2 / (PI * spread * spread) / 4.0;
    float lod = 0.5 * log2(size.x * size.y / (4.0 * PI * float(FILTER_SAMPLES) * max(density, 1e-4))) + 1.0;
    sum += float4(panoramaAt(panorama, options.rotation, light, max(lod, 0.0)), 1.0) * weight;
  }
  return float4(sum.rgb / sum.a, 1.0);
}

#ifdef NIGHT
constant float MOON_RADIUS = 0.026;

float3 starsAt(float3 view, float time) {
  float3 cell = floor(view * 70.0);
  float3 dice = fract(sin(float3(dot(cell, float3(127.1, 311.7, 74.7)), dot(cell, float3(269.5, 183.3, 246.1)), dot(cell, float3(113.5, 271.9, 124.6)))) * 43758.5453);
  if (dice.x < 0.9) return 0.0;
  float3 star = normalize(cell + 0.3 + 0.4 * dice.yzx);
  float strength = pow(fract(dice.x * 10.0), 5.0) * 2.2 + 0.12;
  float twinkle = 0.8 + 0.2 * sin(time * (2.0 + dice.y * 5.0) + dice.z * 40.0);
  return mix(float3(0.75, 0.85, 1.0), float3(1.0, 0.88, 0.7), dice.y) * strength * twinkle * smoothstep(0.0019, 0.0006, length(view - star));
}

float moonCover(float3 view, float3 moon) { return smoothstep(MOON_RADIUS, MOON_RADIUS - 0.0015, length(view - moon)); }

float3 moonAt(float3 view, float3 moon) {
  float3 across = normalize(cross(moon, float3(0.0, 1.0, 0.0)));
  float2 place = float2(dot(view, across), dot(view, cross(across, moon))) / MOON_RADIUS;
  float seas = sin(place.x * 3.1 + 1.3 * sin(place.y * 2.7 + 0.6)) * sin(place.y * 3.7 + 1.1 * sin(place.x * 4.3)) + 0.35 * sin(place.x * 9.0 + place.y * 5.0) * sin(place.y * 11.0);
  return float3(1.0, 0.96, 0.86) * (2.3 - 0.75 * smoothstep(-0.1, 0.7, seas)) * (1.0 - 0.25 * dot(place, place));
}
#endif

fragment float4 backgroundFragment(FullscreenOut in [[stage_in]], constant Frame &frame [[buffer(0)]], texture2d<float> panorama [[texture(0)]]) {
  float4 far = frame.unproject * float4(in.clip, 1.0, 1.0);
#ifdef NIGHT
  float3 view = normalize(far.xyz / far.w);
  // The painted aurora sways a little.
  float sway = 0.006 * smoothstep(0.1, 0.5, view.y) * sin(frame.time * 0.35 + view.x * 9.0);
  float3 color = panoramaAt(panorama, frame.panoramaRotation + sway, view, 0.0) * frame.environmentIntensity;
  color += starsAt(view, frame.time) * smoothstep(0.1, 0.3, view.y);
  return float4(mix(color, moonAt(view, frame.sunWorldDirection.xyz), moonCover(view, frame.sunWorldDirection.xyz)), 1.0);
#else
  return float4(panoramaAt(panorama, frame.panoramaRotation, normalize(far.xyz / far.w), 0.0) * frame.environmentIntensity, 1.0);
#endif
}
