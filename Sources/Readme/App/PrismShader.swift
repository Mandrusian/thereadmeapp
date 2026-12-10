/// The landing page's prism shader, ported from GLSL to Metal and pushed further on saturation.
/// Compiled at launch from source, so the package needs no .metal build step.
enum PrismShader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms { float2 res; float time; float scroll; float2 mouse; float intensity; float pad; };
    struct VOut { float4 pos [[position]]; };

    vertex VOut prismVertex(uint vid [[vertex_id]]) {
        float2 p = float2((vid << 1) & 2, vid & 2);
        VOut o; o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0); return o;
    }

    float2x2 rot(float a) { float c = cos(a), s = sin(a); return float2x2(float2(c, -s), float2(s, c)); }

    // kaleidoscopic fold: crystal facets, plus the distance to the nearest fold line
    float2 crystal(float2 p, thread float &edge, constant Uniforms &u) {
        edge = 1e3;
        for (int i = 0; i < 5; i++) {
            p = abs(p) - float2(0.50, 0.20) * (0.92 + 0.08 * sin(u.time * 0.15 + float(i) * 1.7));
            p = p * rot(0.62 + (u.mouse.x - 0.5) * 0.5 + u.scroll * 0.22 + float(i) * 0.06);
            edge = min(edge, abs(p.y));
        }
        return p;
    }

    // a white beam on the left that fans out the further right it travels
    float lightAt(float2 p, float spread) {
        float w = 0.012 + max(p.x + 0.25, 0.0) * (0.03 + 0.115 * spread);
        float core = 1.0 - smoothstep(0.45, 1.0, abs(p.y) / w);
        return core * smoothstep(-2.4, -0.3, p.x) * (1.0 - smoothstep(0.9, 2.2, p.x));
    }

    fragment float4 prismFragment(VOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
        float2 fc = float2(in.pos.x, u.res.y - in.pos.y);
        float2 uv = (fc - 0.5 * u.res) / u.res.y;
        float ang = 0.60 + (u.mouse.y - 0.5) * 0.18;
        float2 p = rot(ang) * (uv + float2(0.18, 0.30));
        float e;
        float2 f = crystal(p * 1.15, e, u);

        // refraction: facets push each colour channel a different distance
        float2 n = normalize(f + 1e-4) * (0.5 + 0.5 * sin(length(f) * 3.2 + u.time * 0.2));
        float split = smoothstep(-0.25, 1.1, p.x);
        float disp = (0.07 + 0.09 * u.scroll) * split;
        float3 c;
        for (int i = 0; i < 3; i++) {
            float k = float(i) - 1.0;
            float2 q = p + float2(n.x * 0.03, n.y * disp) * k * 1.6;
            q.y += k * split * 0.12;
            c[i] = lightAt(q, 1.0);
        }
        // spectral bands: warm colours ride the top of the fan, magenta and cyan the bottom
        float band = clamp(p.y / (0.04 + max(p.x, 0.0) * 0.22) * 0.5 + 0.5, 0.0, 1.0) * split;
        float3 hue = 0.5 + 0.5 * cos(6.2832 * (band * 0.9 + float3(0.0, 0.33, 0.67)));
        c = mix(c, c * (0.35 + 1.3 * hue) + hue * c.g * 0.35, split);

        float shards = 0.62 + 0.38 * sin(f.x * 9.0 + f.y * 5.0 + u.time * 0.3);
        c *= shards * 1.9;

        c *= u.intensity * 1.25;
        c = 1.0 - exp(-c * 1.9);
        c *= 1.0 - 0.55 * dot(uv * 0.8, uv * 0.8);

        // super saturated: push every colour away from grey on pure black
        float luma = dot(c, float3(0.30, 0.59, 0.11));
        c = clamp(mix(float3(luma), c, 2.4), 0.0, 1.0);

        // faint neutral facet lines, added last so the saturation boost never tints them
        float lines = (0.0045 / (e + 0.0045)) * 0.07 * smoothstep(-0.6, 0.4, p.x) * (1.0 - 0.55 * dot(uv * 0.8, uv * 0.8));
        c = min(c + float3(lines), 1.0);
        return float4(c, 1.0);
    }
    """
}
