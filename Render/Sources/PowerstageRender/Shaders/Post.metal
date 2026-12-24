constant float HIGHLIGHT_LIMIT = 9.0;
constexpr sampler screenSampler(filter::linear, address::clamp_to_edge);

fragment float4 brightFragment(FullscreenOut in [[stage_in]], texture2d<float> scene [[texture(0)]]) {
  float3 color = clamp(scene.sample(screenSampler, in.uv).rgb, 0.0, HIGHLIGHT_LIMIT);
  float brightness = dot(color, float3(0.2126, 0.7152, 0.0722));
  return float4(color * smoothstep(2.2, 2.21, brightness), 1.0);
}

struct Blur {
  float2 stride;
  int count;
  float centreWeight;
};

/// Each tap is a distance in strides and a weight, used on both sides of the centre.
fragment float4 blurFragment(
  FullscreenOut in [[stage_in]], constant Blur &blur [[buffer(0)]], constant float2 *taps [[buffer(1)]], texture2d<float> source [[texture(0)]]
) {
  float3 sum = source.sample(screenSampler, in.uv).rgb * blur.centreWeight;
  for (int tap = 0; tap < blur.count; tap++) {
    float2 reach = blur.stride * taps[tap].x;
    sum += (source.sample(screenSampler, in.uv + reach).rgb + source.sample(screenSampler, in.uv - reach).rgb) * taps[tap].y;
  }
  return float4(sum, 1.0);
}

struct Film {
  float exposure;
  float speedBlur;
  float time;
  float aspect;
};

float3 filmCurve(float3 color, float exposure) {
  const float3x3 toFilm = float3x3(float3(0.59719, 0.07600, 0.02840), float3(0.35458, 0.90834, 0.13383), float3(0.04823, 0.01566, 0.83777));
  const float3x3 toScreen = float3x3(float3(1.60475, -0.10208, -0.00327), float3(-0.53108, 1.10813, -0.07276), float3(-0.07367, -0.00605, 1.07602));
  float3 light = toFilm * color * exposure / 0.6;
  float3 curved = (light * (light + 0.0245786) - 0.000090537) / (light * (0.983729 * light + 0.4329510) + 0.238081);
  return clamp(toScreen * curved, 0.0, 1.0);
}

fragment float4 filmFragment(
  FullscreenOut in [[stage_in]],
  constant Film &film [[buffer(0)]],
  texture2d<float> scene [[texture(0)]],
  array<texture2d<float>, 5> bloom [[texture(1)]]
) {
  float2 fromCentre = in.uv - float2(0.5, 0.48);
  float radius = length(fromCentre * float2(film.aspect, 1.0));
  float blur = film.speedBlur * smoothstep(0.28, 1.0, radius);
  float dither = fract(sin(dot(in.position.xy + film.time, float2(12.9898, 78.233))) * 43758.5453);

  float3 color = 0.0;
  int steps = blur > 0.0 ? 8 : 1;
  for (int step = 0; step < steps; step++) {
    float amount = (float(step) + dither) / 8.0 * blur;
    color += clamp(scene.sample(screenSampler, in.uv - fromCentre * amount).rgb, 0.0, HIGHLIGHT_LIMIT);
  }
  float3 glow = bloom[0].sample(screenSampler, in.uv).rgb * 0.44 + bloom[1].sample(screenSampler, in.uv).rgb * 0.52
    + bloom[2].sample(screenSampler, in.uv).rgb * 0.6 + bloom[3].sample(screenSampler, in.uv).rgb * 0.68 + bloom[4].sample(screenSampler, in.uv).rgb * 0.76;
  color = filmCurve(color / float(steps) + glow * 0.48, film.exposure);
  color = select(1.055 * pow(color, 0.41666) - 0.055, color * 12.92, color <= 0.0031308);
  color *= 1.0 - 0.3 * smoothstep(0.45, 1.15, radius);
  return float4(color + (dither - 0.5) * 0.022, 1.0);
}
