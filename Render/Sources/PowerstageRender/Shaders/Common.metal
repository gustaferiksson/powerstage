#include <metal_stdlib>
using namespace metal;

constant float PI = 3.141592653589793;

struct Frame {
  float4x4 viewMatrix;
  float4x4 projectionMatrix;
  /// From view space to the shadow map.
  float4x4 shadowMatrix;
  float4x4 unproject;
  /// View x and y at depth 1: pixel * xy + zw.
  float4 pixelToView;
  float4 sunDirection;
  float4 sunWorldDirection;
  float4 sunColor;
  float4 ambientColor;
  float4 fogColor;
  float4 fogSunTint;
  float4 lightPosition[6];
  float4 lightColor[6];
  float fogDensity;
  float environmentIntensity;
  float shadowNormalBias;
  float shadowBias;
  float shadowTexel;
  float panoramaRotation;
  float pixelScale;
  float time;
  int lightCount;
};

struct FullscreenOut {
  float4 position [[position]];
  float2 uv;
  float2 clip;
};

vertex FullscreenOut fullscreenVertex(uint id [[vertex_id]]) {
  float2 corner = float2(id % 2, id / 2) * 2.0;
  FullscreenOut out;
  out.uv = corner;
  out.clip = float2(corner.x * 2.0 - 1.0, 1.0 - corner.y * 2.0);
  out.position = float4(out.clip, 1.0, 1.0);
  return out;
}

constexpr sampler panoramaSampler(filter::linear, mip_filter::linear, address::repeat);

float3 panoramaAt(texture2d<float> panorama, float rotation, float3 direction, float lod) {
  float turn = (atan2(direction.z, direction.x) + rotation) / 6.283185307 + 0.5;
  float rise = asin(clamp(direction.y, -1.0, 1.0)) / 3.141592654 + 0.5;
  return panorama.sample(panoramaSampler, float2(turn, rise), level(lod)).rgb;
}

#ifdef NIGHT
/// The lights of the car, in view space.
struct Night {
  float4 left;
  float4 right;
  float4 forward;
  float4 side;
  float4 up;
  /// The strength is the fourth component.
  float4 tail;
};

constant float3 BEAM = float3(1.0, 0.77, 0.46) * 25.0;
constant float3 TAIL = float3(1.0, 0.035, 0.012);

float coneAt(constant Night &night, float3 ray, float toe) {
  float ahead = dot(ray, night.forward.xyz);
  if (ahead < 0.05) return 0.0;
  float2 spread = float2(dot(ray, night.side.xyz) / ahead + toe, dot(ray, night.up.xyz) / ahead);
  float2 tight = spread * float2(7.0, 13.0);
  float2 wide = spread * float2(1.7, 4.2);
  return (exp(-dot(tight, tight)) + 0.3 * exp(-dot(wide, wide))) * smoothstep(0.05, 1.2, ahead);
}

/// What the two lamps throw at a place in view space.
float3 beamsAt(constant Night &night, float3 place) {
  float3 middle = place - (night.left.xyz + night.right.xyz) * 0.5;
  float falloff = 1.0 / (1.0 + dot(middle, middle) / 900.0);
  return BEAM * falloff * (coneAt(night, place - night.left.xyz, 0.05) + coneAt(night, place - night.right.xyz, -0.05));
}

float3 tailLightAt(constant Night &night, float3 place) {
  float3 ray = place - night.tail.xyz;
  return TAIL * night.tail.w * smoothstep(-0.1, 1.4, -dot(ray, night.forward.xyz)) / (0.5 + dot(ray, ray) * 0.6);
}
#endif
