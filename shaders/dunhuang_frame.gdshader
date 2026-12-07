shader_type canvas_item;

// ---------------------------------------------------------------------------
//  Dunhuang mural board frame.
//  Earth-red lacquer slab, a 石青 (azurite) band of 联珠 beads, a scrolling
//  ochre vine, gold hairlines and a dark recessed playfield well.
//  inner_pad must match board.gd's grid rectangle.
// ---------------------------------------------------------------------------

uniform vec4 frame_red       : source_color = vec4(0.590, 0.255, 0.165, 1.0);
uniform vec4 frame_red_dark  : source_color = vec4(0.360, 0.140, 0.092, 1.0);
uniform vec4 band_blue       : source_color = vec4(0.155, 0.375, 0.470, 1.0);
uniform vec4 band_green      : source_color = vec4(0.285, 0.520, 0.405, 1.0);
uniform vec4 gold            : source_color = vec4(0.800, 0.640, 0.305, 1.0);
uniform vec4 cream           : source_color = vec4(0.945, 0.875, 0.705, 1.0);
uniform vec4 well_color      : source_color = vec4(0.145, 0.080, 0.052, 1.0);
uniform float inner_pad : hint_range(0.05, 0.20) = 0.0923;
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
    for (int i = 0; i < 4; i++) {
        value += amplitude * vnoise(p);
        p = vec2(p.x * 1.58 - p.y * 1.21, p.x * 1.21 + p.y * 1.58);
        p += vec2(2.1, 5.7);
        amplitude *= 0.5;
    }
    return value;
}

float sd_round_box(vec2 p, vec2 half_size, float radius) {
    vec2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

// Bead dots laid along a line at a fixed radial distance from the outer edge.
float bead_ring_line(float along, float rim, float radius, float period, float r0, float r1) {
    float arc = (fract(along / period + 0.5) - 0.5) * period;
    float d = length(vec2(rim - radius, arc));
    return 1.0 - smoothstep(r0, r1, d);
}

void fragment() {
    vec2 p = UV - 0.5;
    vec2 shape_p = p * vec2(frame_aspect, 1.0);

    float panel_d = sd_round_box(shape_p, vec2(0.486 * frame_aspect, 0.486), 0.026);
    float aa = max(fwidth(panel_d), 0.0001);
    float inside = 1.0 - smoothstep(-aa, aa, panel_d);
    float rim = -panel_d;   // distance inward from the outer edge

    // contact shadow inside the control rect
    float shadow_d = sd_round_box(shape_p - vec2(0.0, 0.010), vec2(0.480 * frame_aspect, 0.480), 0.028);
    float shadow = (1.0 - smoothstep(-0.004, 0.045, shadow_d)) * (1.0 - inside);

    // ---- earth-red plaster body -------------------------------------------
    float grain = fbm(p * vec2(8.0, 15.0) + vec2(2.4, 7.1));
    float fine = vnoise(p * 118.0 + vec2(1.4, 9.3));
    float vertical = clamp(0.5 - p.y, 0.0, 1.0);
    vec3 body = mix(frame_red_dark.rgb, frame_red.rgb, 0.34 + vertical * 0.26 + grain * 0.58);
    body *= 0.92 + fine * 0.13;

    float pool = smoothstep(0.54, 0.86, fbm(p * 4.6 + vec2(4.8, 1.1)));
    body = mix(body, frame_red_dark.rgb, pool * 0.24);

    float crack = 1.0 - smoothstep(0.0, 0.008, abs(fbm(p * 11.0 + vec2(3.0, 6.0)) - 0.5));
    body = mix(body, frame_red_dark.rgb * 0.70, crack * 0.14);

    // raised outer bevel
    float edge_dist = -panel_d;
    float outer_bevel = 1.0 - smoothstep(0.0, 0.010, edge_dist);
    float top_left = clamp(0.60 - p.y * 1.55 - p.x * 0.65, 0.0, 1.0);
    body += cream.rgb * outer_bevel * top_left * 0.055;
    body *= 1.0 - outer_bevel * clamp(0.30 + p.y * 0.7, 0.0, 1.0) * 0.12;

    // ---- periodic detail along the frame perimeter ------------------------
    float use_vertical = step(abs(shape_p.y), abs(shape_p.x));
    float along = mix(shape_p.x, shape_p.y, use_vertical);

    // gold outer hairline
    float outer_gold = 1.0 - smoothstep(0.0006, 0.0018, abs(rim - 0.0032));
    body = mix(body, gold.rgb, outer_gold * 0.94);

    // broad azurite band
    float blue_band = smoothstep(0.0090, 0.0120, rim) * (1.0 - smoothstep(0.0320, 0.0350, rim));
    float band_mottle = 0.86 + 0.24 * fbm(p * 18.0 + vec2(2.0, 8.0));
    body = mix(body, band_blue.rgb * band_mottle, blue_band * 0.90);

    // 联珠 beads marching around the azurite band
    float bead_arc = (fract(along / 0.052) - 0.5) * 0.052;
    float bead_d = length(vec2(rim - 0.0222, bead_arc));
    float bead = 1.0 - smoothstep(0.0085, 0.0118, bead_d);
    body = mix(body, gold.rgb, bead * 0.45);
    body = mix(body, cream.rgb, (1.0 - smoothstep(0.0062, 0.0090, bead_d)) * 0.92);

    // gold rails either side of the bead band
    float gold_a = 1.0 - smoothstep(0.0006, 0.0018, abs(rim - 0.0356));
    float gold_b = 1.0 - smoothstep(0.0005, 0.0015, abs(rim - 0.0080));
    body = mix(body, gold.rgb, max(gold_a, gold_b) * 0.82);

    // scrolling ochre vine on the red band
    float wave = sin(along * 122.0) * 0.0020 + sin(along * 244.0 + 1.3) * 0.0007;
    float vine_mask = smoothstep(0.0370, 0.0392, rim) * (1.0 - smoothstep(0.0520, 0.0542, rim));
    float vine_line = 1.0 - smoothstep(0.0014, 0.0036, abs(rim - (0.0455 + wave)));
    float vine_dots = bead_ring_line(along, rim, 0.0455 + wave, 0.069, 0.0062, 0.0090);
    body = mix(body, gold.rgb * 0.90, vine_line * vine_mask * 0.60);
    body = mix(body, cream.rgb, vine_dots * vine_mask * 0.55);

    // slim malachite hairliner before the recess
    float green_line = 1.0 - smoothstep(0.0005, 0.0016, abs(rim - 0.0570));
    body = mix(body, band_green.rgb, green_line * 0.86);

    // tiny diamonds at the four corners
    vec2 ap = abs(shape_p) - vec2(0.452 * frame_aspect, 0.452);
    float corner_d = abs(ap.x) + abs(ap.y);
    float corner_diamond = 1.0 - smoothstep(0.008, 0.013, abs(corner_d - 0.024));
    body = mix(body, gold.rgb, corner_diamond * 0.72);

    // ---- recessed playfield well ------------------------------------------
    float inner_d = panel_d + inner_pad;
    float inner_inside = 1.0 - smoothstep(-aa, aa, inner_d);
    float inner_lip = 1.0 - smoothstep(0.0, 0.030, -inner_d);

    vec3 well = well_color.rgb;
    float well_wash = fbm(p * 5.6 + vec2(8.6, 0.6));
    well = mix(well, band_blue.rgb * 0.22, well_wash * 0.20);
    well += frame_red.rgb * 0.055 * smoothstep(0.0, 0.22, -inner_d);

    float lip_light = clamp(0.52 - p.y * 1.6 - p.x * 0.4, 0.0, 1.0);
    well *= mix(1.0, 0.48, inner_lip);
    well += gold.rgb * inner_lip * lip_light * 0.09;

    float rim_soft = 1.0 - smoothstep(0.0018, 0.0054, abs(inner_d));
    float rim_hard = 1.0 - smoothstep(0.0005, 0.0018, abs(inner_d));
    well = mix(well, gold.rgb * 0.55, rim_soft * 0.48);
    well = mix(well, gold.rgb, rim_hard * 0.94);

    float jade_line = 1.0 - smoothstep(0.0005, 0.0017, abs(inner_d + 0.0046));
    well = mix(well, band_green.rgb * 0.82, jade_line * 0.62);

    body = mix(body, well, inner_inside);

    // faint highlight outside the recess
    float outer_lip = 1.0 - smoothstep(0.0, 0.009, abs(inner_d + 0.0016));
    body += cream.rgb * outer_lip * 0.050 * (1.0 - inner_inside);

    // outer edge sheen
    float rim_glow = 1.0 - smoothstep(0.0, 0.0032, edge_dist);
    body += cream.rgb * rim_glow * 0.070;

    vec3 out_color = mix(vec3(0.030, 0.015, 0.010), body, inside);
    float out_alpha = clamp(inside + shadow * 0.62, 0.0, 1.0);
    COLOR = vec4(out_color, out_alpha);
}
