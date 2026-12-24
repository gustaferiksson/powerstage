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

fragment float4 backgroundFragment(FullscreenOut in [[stage_in]], constant Frame &frame [[buffer(0)]], texture2d<float> panorama [[texture(0)]]) {
  float4 far = frame.unproject * float4(in.clip, 1.0, 1.0);
  return float4(panoramaAt(panorama, frame.panoramaRotation, normalize(far.xyz / far.w), 0.0) * frame.environmentIntensity, 1.0);
}
