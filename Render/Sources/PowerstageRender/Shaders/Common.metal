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
  float fogDensity;
  float environmentIntensity;
  float shadowNormalBias;
  float shadowBias;
  float shadowTexel;
  float panoramaRotation;
  float pixelScale;
  float time;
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
