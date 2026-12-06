shader_type canvas_item;
render_mode blend_mix, unshaded;

// 场景切换的水墨扫过。progress 0 = 透明，1 = 全屏墨色。

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ink_color : source_color = vec4(0.055, 0.065, 0.058, 1.0);
uniform vec4 edge_color : source_color = vec4(0.300, 0.220, 0.120, 1.0);

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
    float value = 0.0;
    float amplitude = 0.5;
    for (int i = 0; i < 4; i++) {
        value += amplitude * vnoise(p);
        p = vec2(p.x * 1.62 - p.y * 1.18, p.x * 1.18 + p.y * 1.62);
        p += vec2(2.1, 4.7);
        amplitude *= 0.5;
    }
    return value;
}

void fragment() {
    vec2 uv = UV;
    float n = fbm(uv * vec2(5.0, 9.0) + 1.3);
    float front = progress * 1.28 - 0.14;
    float edge = uv.x + (n - 0.5) * 0.24;

    float cover = 1.0 - smoothstep(front - 0.14, front, edge);
    float rim = smoothstep(front - 0.24, front - 0.03, edge)
              * (1.0 - smoothstep(front - 0.03, front + 0.05, edge));

    vec3 color = mix(ink_color.rgb, edge_color.rgb, rim * 0.36);
    color *= 0.94 + 0.12 * fbm(uv * 18.0);
    COLOR = vec4(color, clamp(cover, 0.0, 1.0));
}
