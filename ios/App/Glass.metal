#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Signed distance to a rounded box: negative inside.
static float roundedBox(float2 p, float2 half_size, float radius) {
    float2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

// A thick glass drop over the layer. The flat middle shows the track as is; towards the rim the
// surface curves, so each pixel looks further inward and the track bulges out to meet the edge.
[[ stitchable ]] half4 glassDrop(float2 position, SwiftUI::Layer layer, float2 center, float2 halfSize,
                                 float night, float corona) {
    float2 p = position - center;
    float radius = halfSize.x * 0.96;
    float d = roundedBox(p, halfSize, radius);
    half4 outside = layer.sample(position);
    if (d > 1.0) return outside;

    float2 n = normalize(float2(
        roundedBox(p + float2(1, 0), halfSize, radius) - roundedBox(p - float2(1, 0), halfSize, radius),
        roundedBox(p + float2(0, 1), halfSize, radius) - roundedBox(p - float2(0, 1), halfSize, radius)) + 1e-5);
    float t = clamp(1.0 + d / 62.0, 0.0, 1.0);        // 0 in the flat middle, 1 at the rim
    float2 offset = -n * float2(44.0, 58.0) * pow(t, 2.6);     // gentler sideways, so the track keeps its ends

    // Red and blue bend slightly differently: a thin colour fringe at the rim.
    half4 color = layer.sample(position + offset);
    color.r = layer.sample(position + offset * 1.018).r;
    color.b = layer.sample(position + offset * 0.982).b;

    float day = 1.0 - night;
    float2 light = normalize(float2(-0.35, -1.0));
    float facing = pow(abs(dot(n, light)), 2.0);      // top and bottom catch the light

    // Premultiplied "white over": body tint, inner glow, then the bright rim.
    float glow = pow(t, 5.0) * (0.10 + 0.22 * facing) * (1.0 - 0.9 * night);
    float rim = smoothstep(-4.0, -1.0, d) * (0.40 + 0.55 * facing) * (1.0 - 0.72 * night);
    float2 spot = (p - float2(-halfSize.x * 0.08, -halfSize.y + 34.0)) / float2(24.0, 11.0);
    float specular = exp(-dot(spot, spot)) * 0.9 * day;
    float white = clamp(0.07 * day + 0.015 + glow + rim + specular, 0.0, 1.0);
    color = color * half(1.0 - white) + half4(half(white));

    // The eclipse's corona catches the lower right rim.
    float catching = smoothstep(-5.0, -1.0, d) * pow(max(dot(n, normalize(float2(1.0, 1.0))), 0.0), 2.0) * corona;
    color = mix(color, half4(1.0, 0.84, 0.55, 1.0), half(catching * 0.85));

    return mix(color, outside, half(smoothstep(-0.75, 0.75, d)));
}
