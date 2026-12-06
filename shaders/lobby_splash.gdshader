shader_type canvas_item;
render_mode blend_mix, unshaded;

// 大厅局部泼墨/飞溅笔触：透明叠加在宣纸背景上。
// 只压边角和标题附近，不铺满画面，保证右侧模式卡可读。

uniform vec4 ink_color : source_color = vec4(0.070, 0.085, 0.075, 1.0);
uniform vec4 accent_color : source_color = vec4(0.520, 0.150, 0.110, 1.0);
uniform vec4 gold_color : source_color = vec4(0.760, 0.610, 0.330, 1.0);
uniform float strength : hint_range(0.0, 1.5) = 1.0;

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
        p += vec2(2.3, 5.1);
        amplitude *= 0.5;
    }
    return value;
}

vec2 rotate2(vec2 p, float angle) {
    float c = cos(angle);
    float s = sin(angle);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float splash_mask(vec2 uv, vec2 center, float radius, float seed, float aspect) {
    vec2 d = uv - center;
    d.x *= aspect;
    float r = length(d);
    float n = fbm(d * 8.0 + seed);
    float body = 1.0 - smoothstep(radius * (0.50 + 0.42 * n), radius * 1.28, r);

    float angle = atan(d.y, d.x);
    float spikes = fbm(vec2(angle * 2.8 + seed, r * 5.5));
    body += (1.0 - smoothstep(radius * 0.65, radius * 1.85, r))
          * smoothstep(0.58, 0.90, spikes) * 0.55;

    body *= 0.62 + 0.38 * fbm(d * 18.0 + seed * 2.0);
    return clamp(body, 0.0, 1.0);
}

// 小而锐利的飞溅点：与大面积湿墨分开，形成笔触甩出的颗粒感。
float flick_mask(vec2 uv, vec2 center, float radius, float seed, float aspect) {
    vec2 d = uv - center;
    d.x *= aspect;
    float r = length(d);
    float n = fbm(d * 34.0 + seed);
    float body = 1.0 - smoothstep(radius * (0.45 + 0.35 * n), radius * 1.15, r);
    float tail = (1.0 - smoothstep(radius * 0.6, radius * 2.4, r))
               * smoothstep(0.58, 0.84, fbm(vec2(atan(d.y, d.x) * 3.2 + seed, r * 10.0)));
    return clamp(max(body, tail * 0.55), 0.0, 1.0);
}

void fragment() {
    vec2 uv = UV;
    float aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 0.000001);

    float s1 = splash_mask(uv, vec2(0.055, 0.18), 0.155, 1.7, aspect);
    float s2 = splash_mask(uv, vec2(0.115, 0.74), 0.125, 7.3, aspect);
    float s3 = splash_mask(uv, vec2(0.945, 0.11), 0.105, 3.9, aspect);
    float s4 = splash_mask(uv, vec2(0.905, 0.89), 0.135, 11.2, aspect);
    float s5 = splash_mask(uv, vec2(0.52, 0.985), 0.070, 5.6, aspect);

    float f1 = flick_mask(uv, vec2(0.075, 0.105), 0.032, 2.3, aspect);
    float f2 = flick_mask(uv, vec2(0.105, 0.335), 0.026, 6.1, aspect);
    float f3 = flick_mask(uv, vec2(0.225, 0.075), 0.020, 8.7, aspect);
    float f4 = flick_mask(uv, vec2(0.900, 0.075), 0.028, 4.4, aspect);
    float f5 = flick_mask(uv, vec2(0.930, 0.305), 0.022, 9.2, aspect);
    float f6 = flick_mask(uv, vec2(0.865, 0.925), 0.032, 12.0, aspect);
    float f7 = flick_mask(uv, vec2(0.160, 0.935), 0.026, 14.5, aspect);
    float f8 = flick_mask(uv, vec2(0.485, 0.985), 0.018, 17.1, aspect);

    // 斜向干笔扫过标题区，像一笔扫开的淡墨。
    vec2 q = rotate2(uv - vec2(0.18, 0.49), -0.38);
    float streak = (1.0 - smoothstep(0.0, 0.075, abs(q.y)))
                 * (1.0 - smoothstep(0.12, 0.46, abs(q.x)));
    streak *= smoothstep(0.36, 0.74, fbm(q * vec2(7.0, 52.0) + vec2(4.2, 1.1)));
    streak *= 0.52 + 0.48 * vnoise(q * vec2(120.0, 28.0));

    // 稀疏飞溅点：按网格撒开，避免规则排列。
    vec2 grid = vec2(58.0, 72.0);
    vec2 cell = floor(uv * grid);
    vec2 local = fract(uv * grid) - 0.5;
    vec2 jitter = vec2(hash21(cell + 1.7), hash21(cell + 9.3)) - 0.5;
    float drop = step(0.948, hash21(cell))
               * (1.0 - smoothstep(0.02, 0.11, length(local - jitter * 0.42)));

    float ink_alpha = max(max(s1, s2 * 0.92), max(s3, s4) * 0.82);
    ink_alpha = max(ink_alpha, s5 * 0.75);
    ink_alpha = ink_alpha * 0.28 + streak * 0.16 + drop * 0.40;
    ink_alpha = max(ink_alpha, max(max(f1, f2), max(f3, f4)) * 0.58);
    ink_alpha = max(ink_alpha, max(max(f5, f6), max(f7, f8)) * 0.58);

    // 少量金色颗粒，作为厚涂飞溅的高光。
    float gold_speck = step(0.997, hash21(cell + 4.4)) * 0.35;

    vec3 color = mix(ink_color.rgb, accent_color.rgb, smoothstep(0.42, 0.82, fbm(uv * 4.2 + 2.0)));
    color = mix(color, gold_color.rgb, gold_speck);

    float breath = 0.93 + 0.07 * sin(TIME * 0.18);
    float alpha = clamp(ink_alpha * strength * breath, 0.0, 0.58);
    COLOR = vec4(color, alpha);
}
