struct PointLook {
  float4 shade;
  float4 sunlit;
  float4x4 modelMatrix;
};

struct PointOut {
  float4 position [[position]];
  float size [[point_size]];
  float opacity;
  float3 view;
  float spin [[flat]];
  float lift [[flat]];
  float extent [[flat]];
#ifdef NIGHT
  float3 light [[flat]];
#endif
};

vertex PointOut pointVertex(
  uint id [[vertex_id]],
  constant Frame &frame [[buffer(0)]],
  constant PointLook &look [[buffer(1)]],
  const device packed_float3 *positions [[buffer(2)]],
  const device float *sizes [[buffer(3)]],
  const device float *opacities [[buffer(4)]],
  const device float *grounds [[buffer(5)]]
#ifdef NIGHT
  , constant Night &night [[buffer(6)]]
#endif
) {
  float3 position = positions[id];
  float size = sizes[id];
  float4 viewPosition = frame.viewMatrix * look.modelMatrix * float4(position, 1.0);
  PointOut out;
  out.lift = position.y - grounds[id];
  out.extent = size;
  out.spin = float(id) * 2.4;
  out.opacity = opacities[id] * smoothstep(0.4, 1.6, -viewPosition.z);
  out.view = (float4(viewPosition.xyz, 0.0) * frame.viewMatrix).xyz;
  out.size = min(size * frame.pixelScale / max(0.1, -viewPosition.z), 420.0);
  out.position = frame.projectionMatrix * viewPosition;
  float4 nearer = frame.projectionMatrix * float4(viewPosition.xy, viewPosition.z + min(size * 0.4, -viewPosition.z * 0.2), 1.0);
  out.position.z = nearer.z / nearer.w * out.position.w;
#ifdef NIGHT
  out.light = frame.sunColor.rgb * 0.2 + beamsAt(night, viewPosition.xyz) * (size < 0.06 ? 0.7 : 0.12) + tailLightAt(night, viewPosition.xyz) * 0.3;
#endif
  if (opacities[id] <= 0.0) out.position = float4(0.0, 0.0, -2.0, 1.0);
  return out;
}

constexpr sampler puffSampler(filter::linear, mip_filter::linear, address::clamp_to_edge);

fragment float4 pointFragment(
  PointOut in [[stage_in]],
  float2 corner [[point_coord]],
  constant Frame &frame [[buffer(0)]],
  constant PointLook &look [[buffer(1)]],
  texture2d<float> puff [[texture(0)]]
) {
  float2 centre = corner - 0.5;
  float2 turned = float2x2(float2(cos(in.spin), sin(in.spin)), float2(-sin(in.spin), cos(in.spin))) * centre + 0.5;
  float alpha = puff.sample(puffSampler, turned).a * in.opacity * smoothstep(0.5, 0.3, length(centre));
  alpha *= smoothstep(-0.05, 0.12 + in.extent * 0.3, in.lift - centre.y * in.extent);
  if (alpha < 0.004) discard_fragment();
#ifdef NIGHT
  return float4(look.shade.rgb * in.light, alpha);
#endif
  float backlight = pow(max(dot(normalize(in.view), frame.sunWorldDirection.xyz), 0.0), 4.0);
  return float4(look.shade.rgb + look.sunlit.rgb * (0.5 + 1.5 * backlight), alpha);
}
