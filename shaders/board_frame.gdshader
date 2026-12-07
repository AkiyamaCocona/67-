shader_type canvas_item;

// ---------------------------------------------------------------------------
//  Carved ink-stone board frame: floating shadow, lacquer grain, raised bevel,
//  double gold trim and a recessed jade-dark playfield well.
//  inner_pad must match the value used by board.gd for the grid rectangle.
// ---------------------------------------------------------------------------

uniform vec4 lacquer_dark  : source_color = vec4(0.082, 0.098, 0.080, 1.0);
uniform vec4 lacquer_light : source_color = vec4(0.225, 0.205, 0.145, 1.0);
uniform vec4 gold_dark     : source_color = vec4(0.355, 0.265, 0.125, 1.0);
uniform vec4 gold_light    : source_color = vec4(0.900, 0.755, 0.445, 1.0);
uniform vec4 recess_color  : source_color = vec4(0.050, 0.070, 0.057, 1.0);
uniform vec4 jade_inlay    : source_color = vec4(0.235, 0.385, 0.305, 1.0);
uniform float inner_pad : hint_range(0.05, 0.20) = 0.0923;
// 非方形控件（例如商店下方的备用棋盘条）需要按像素等比修正，
// 否则竖向边带会被拉伸成厚黑边。1.0 = 原来的方形棋盘行为。
uniform float frame_aspect : hint_range(0.25, 4.0) = 1.0;

float sd_round_box(vec2 p, vec2 half_size, float radius) {
    vec2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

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
        p = vec2(p.x * 1.58 - p.y * 1.21, p.x * 1.21 + p.y * 1.58);
        p += vec2(2.1, 5.7);
        amplitude *= 0.5;
    }
    return value;
}

void fragment() {
    vec2 p = UV - 0.5;
    vec2 shape_p = p * vec2(frame_aspect, 1.0);

    float panel_d = sd_round_box(shape_p, vec2(0.486 * frame_aspect, 0.486), 0.026);
    float aa = max(fwidth(panel_d), 0.0001);
    float inside = 1.0 - smoothstep(-aa, aa, panel_d);

    // Contact shadow, kept inside the control rect so it never clips.
    float shadow_d = sd_round_box(shape_p - vec2(0.0, 0.010), vec2(0.480 * frame_aspect, 0.480), 0.028);
    float shadow = 1.0 - smoothstep(-0.004, 0.045, shadow_d);
    shadow *= 1.0 - inside;

    // ---- lacquer body ------------------------------------------------------
    float grain = fbm(p * vec2(7.5, 17.0) + vec2(3.2, 8.7));
    float fine  = vnoise(p * 95.0 + vec2(1.4, 9.3));
    float vertical = clamp(0.5 - p.y, 0.0, 1.0);
    vec3 body = mix(lacquer_dark.rgb, lacquer_light.rgb, vertical * 0.34 + grain * 0.60);
    body *= 0.93 + fine * 0.11;

    // subtle green-grey ink pooling, so the frame feels like carved stone
    float pooling = smoothstep(0.58, 0.86, fbm(p * 4.8 + vec2(4.4, 1.2)));
    body = mix(body, mix(lacquer_dark.rgb, jade_inlay.rgb, 0.22), pooling * 0.20);

    // ---- raised outer bevel ------------------------------------------------
    float edge_dist = -panel_d;
    float outer_bevel = 1.0 - smoothstep(0.0, 0.009, edge_dist);
    float top_left = clamp(0.60 - p.y * 1.55 - p.x * 0.65, 0.0, 1.0);
    body += vec3(0.080, 0.072, 0.042) * outer_bevel * top_left;
    body *= 1.0 - outer_bevel * clamp(0.30 + p.y * 0.7, 0.0, 1.0) * 0.13;

    // fine gold dust in the lacquer
    float dust = smoothstep(0.82, 0.97, vnoise(p * 150.0 + vec2(7.0, 2.0)));
    body += gold_light.rgb * dust * 0.035;

    // ---- gold trim ---------------------------------------------------------
    float gold_glint = smoothstep(0.25, 0.85, fbm(p * 2.6 + vec2(1.2, 8.0)) + vertical * 0.35);
    vec3 gold = mix(gold_dark.rgb, gold_light.rgb, gold_glint);

    float line_outer = 1.0 - smoothstep(0.0007, 0.0025, abs(panel_d + 0.0095));
    float line_inner = 1.0 - smoothstep(0.0004, 0.0015, abs(panel_d + 0.0165));
    float line_dark  = 1.0 - smoothstep(0.0010, 0.0030, abs(panel_d + 0.0130));

    body = mix(body, gold_dark.rgb * 0.48, line_dark * 0.9);
    body = mix(body, gold, line_outer * 0.92);
    body = mix(body, gold * 0.72, line_inner * 0.68);

    // a quieter inlaid hairline in the middle of the lacquer band
    float line_mid = 1.0 - smoothstep(0.0004, 0.0014, abs(panel_d + 0.0360));
    body = mix(body, gold * 0.48, line_mid * 0.30);

    // tiny antique chips along the gold trim
    float chip = smoothstep(0.84, 0.93, vnoise(vec2(atan(p.y, p.x) * 86.0, 12.0)));
    body = mix(body, gold * 0.55, line_outer * chip * 0.34);

    // ---- recessed playfield well ------------------------------------------
    float inner_d = panel_d + inner_pad;
    float inner_inside = 1.0 - smoothstep(-aa, aa, inner_d);
    float inner_lip = 1.0 - smoothstep(0.0, 0.042, -inner_d);

    vec3 well = recess_color.rgb;
    float well_wash = fbm(p * 6.2 + vec2(9.1, 0.4));
    well = mix(well, jade_inlay.rgb * 0.34, well_wash * 0.25);
    well += vec3(0.012, 0.021, 0.014) * smoothstep(0.0, 0.22, -inner_d);

    // inner lip catches light on the top edge and drops into shadow at the base
    float lip_light = clamp(0.52 - p.y * 1.6 - p.x * 0.4, 0.0, 1.0);
    well *= mix(1.0, 0.48, inner_lip);
    well += gold_light.rgb * inner_lip * lip_light * 0.10;

    float rim = 1.0 - smoothstep(0.0005, 0.0019, abs(inner_d));
    float rim_soft = 1.0 - smoothstep(0.0020, 0.0055, abs(inner_d));
    well = mix(well, gold_dark.rgb * 0.62, rim_soft * 0.50);
    well = mix(well, gold, rim * 0.92);

    // a second, thinner jade hairliner inside the gold rim
    float jade_line = 1.0 - smoothstep(0.0005, 0.0018, abs(inner_d + 0.0045));
    well = mix(well, jade_inlay.rgb * 0.72, jade_line * 0.56);

    body = mix(body, well, inner_inside);

    // faint highlight just outside the recess: makes the gold rim look inset
    float outer_lip = 1.0 - smoothstep(0.0, 0.010, abs(inner_d + 0.0015));
    body += gold_light.rgb * outer_lip * 0.055 * (1.0 - inner_inside);

    // ---- outer edge sheen --------------------------------------------------
    float rim_glow = 1.0 - smoothstep(0.0, 0.0032, edge_dist);
    body += gold_light.rgb * rim_glow * 0.085;

    float shadow_alpha = shadow * 0.62;
    vec3 out_color = mix(vec3(0.018, 0.026, 0.021), body, inside);
    float out_alpha = clamp(inside + shadow_alpha, 0.0, 1.0);

    COLOR = vec4(out_color, out_alpha);
}
