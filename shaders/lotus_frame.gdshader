shader_type canvas_item;

// ---------------------------------------------------------------------------
//  Plain, thin frame for the ink-lotus board.
//  A cream paper slab, two hairline rules and a dark well behind the grid.
//  inner_pad must match board.gd's LOTUS_PAD_RATIO.
// ---------------------------------------------------------------------------

uniform vec4 paper_color  : source_color = vec4(0.965, 0.941, 0.882, 1.0);
uniform vec4 paper_shadow : source_color = vec4(0.820, 0.745, 0.610, 1.0);
uniform vec4 ink_color    : source_color = vec4(0.075, 0.060, 0.048, 1.0);
uniform vec4 well_color   : source_color = vec4(0.098, 0.078, 0.060, 1.0);
uniform float inner_pad : hint_range(0.02, 0.10) = 0.040;
// 非方形控件按像素等比修正，避免上下边框被拉伸成厚黑边。
uniform float frame_aspect : hint_range(0.25, 4.0) = 1.0;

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
    for (int i = 0; i < 3; i++) {
        value += amplitude * vnoise(p);
        p = vec2(p.x * 1.60 - p.y * 1.20, p.x * 1.20 + p.y * 1.60);
        p += vec2(2.4, 5.2);
        amplitude *= 0.5;
    }
    return value;
}

float sd_round_box(vec2 p, vec2 half_size, float radius) {
    vec2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

void fragment() {
    vec2 p = UV - 0.5;
    vec2 shape_p = p * vec2(frame_aspect, 1.0);

    float panel_d = sd_round_box(shape_p, vec2(0.490 * frame_aspect, 0.490), 0.010);
    float aa = max(fwidth(panel_d), 0.0001);
    float inside = 1.0 - smoothstep(-aa, aa, panel_d);
    float depth = -panel_d;

    float shadow_d = sd_round_box(shape_p - vec2(0.0, 0.008), vec2(0.486 * frame_aspect, 0.486), 0.012);
    float shadow = (1.0 - smoothstep(-0.003, 0.034, shadow_d)) * (1.0 - inside);

    // ---- paper slab --------------------------------------------------------
    float grain = fbm(p * 7.0 + vec2(3.0, 8.0));
    float fine = vnoise(p * 120.0 + vec2(2.0, 7.0));
    vec3 body = paper_color.rgb * (0.985 + grain * 0.030);
    body += (fine - 0.5) * 0.014;

    float blot = smoothstep(0.58, 0.90, fbm(p * 2.5 + vec2(5.0, 1.0)));
    body = mix(body, paper_shadow.rgb, blot * 0.055);

    // a gentle top-left lift keeps the flat frame from looking dead
    body += vec3(0.020, 0.016, 0.008) * clamp(0.55 - p.y - p.x * 0.35, 0.0, 1.0) * 0.30;

    // ---- two hairline rules ------------------------------------------------
    float outer_rule = 1.0 - smoothstep(0.0007, 0.0018, abs(depth - 0.0042));
    float inner_rule = 1.0 - smoothstep(0.0006, 0.0016, abs(depth - 0.0118));
    body = mix(body, ink_color.rgb, outer_rule * 0.86);
    body = mix(body, ink_color.rgb, inner_rule * 0.78);

    // ---- dark recessed well ------------------------------------------------
    float well_d = panel_d + inner_pad;
    float well_inside = 1.0 - smoothstep(-aa, aa, well_d);

    vec3 well = well_color.rgb;
    float well_wash = fbm(p * 6.0 + vec2(8.0, 0.5));
    well = mix(well, ink_color.rgb, 0.24 + well_wash * 0.10);

    float lip = 1.0 - smoothstep(0.0, 0.006, -well_d);
    well *= mix(1.0, 0.72, lip);

    float well_rim = 1.0 - smoothstep(0.0006, 0.0019, abs(well_d));
    well = mix(well, ink_color.rgb * 0.40, well_rim * 0.55);

    body = mix(body, well, well_inside);

    // thin ink outline on the cream side of the well
    float rim_outline = 1.0 - smoothstep(0.0005, 0.0015, abs(well_d + 0.0012));
    body = mix(body, ink_color.rgb, rim_outline * 0.55 * (1.0 - well_inside));

    // outer edge catches the paper light
    float edge = 1.0 - smoothstep(0.0, 0.0028, depth);
    body += vec3(0.030, 0.024, 0.012) * edge * 0.30;

    vec3 out_color = mix(vec3(0.030, 0.022, 0.015), body, inside);
    float out_alpha = clamp(inside + shadow * 0.50, 0.0, 1.0);
    COLOR = vec4(out_color, out_alpha);
}
