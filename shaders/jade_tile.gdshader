shader_type canvas_item;
render_mode blend_mix;

// ---------------------------------------------------------------------------
//  Polished jade tile.  The cloudy stone grain is intentionally kept very
//  low-contrast: the requested look is a flat, evenly polished jade face with
//  a soft specular sheen and a carved, light-catching chamfer.
// ---------------------------------------------------------------------------

uniform vec4 jade_color  : source_color = vec4(0.870, 0.900, 0.825, 1.0);
uniform vec4 jade_edge   : source_color = vec4(0.500, 0.620, 0.525, 1.0);
uniform vec4 gold_color  : source_color = vec4(0.760, 0.610, 0.325, 1.0);
uniform vec4 sheen_color : source_color = vec4(1.000, 0.985, 0.865, 1.0);
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float selected_amount : hint_range(0.0, 1.0) = 0.0;
uniform float press_flash : hint_range(0.0, 1.0) = 0.0;
uniform float tile_seed = 0.0;

// Board-space ink wash for the borderless board.  board_origin/extent map this
// tile's UV into the whole playfield so the gradient and blooms stay continuous
// from tile to tile.
uniform float wash_enabled : hint_range(0.0, 1.0) = 0.0;
uniform vec2 board_origin = vec2(0.0, 0.0);
uniform float board_extent = 0.125;
uniform float wash_gain : hint_range(0.0, 1.0) = 1.0;
uniform float wash_flip : hint_range(0.0, 1.0) = 0.0;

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
        p = vec2(p.x * 1.67 - p.y * 1.13, p.x * 1.13 + p.y * 1.67);
        p += vec2(3.1, 1.7);
        amplitude *= 0.5;
    }
    return value;
}

float sd_round_box(vec2 p, vec2 half_size, float radius) {
    vec2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

// A 45-degree light-to-deep tone ramp plus soft ink blooms, evaluated in board
// space.  1.0 leaves the tile untouched (framed board).
float ink_wash(vec2 buv) {
    float diag = clamp((buv.x + buv.y) * 0.5, 0.0, 1.0);
    float ramp = smoothstep(0.0, 1.0, diag);
    // Light tiles brighten toward the top-left; dark tiles brighten toward the
    // bottom-right, so the two checker colours sweep in opposite directions.
    ramp = mix(ramp, 1.0 - ramp, wash_flip);
    float tone = mix(1.09, 0.60, ramp);

    // Distort the wash so the blooms wander organically instead of following a
    // regular noise grid.
    vec2 warp = vec2(
        fbm(buv * 2.1 + vec2(1.3, 4.6)),
        fbm(buv * 2.1 + vec2(6.7, 2.9))
    );
    vec2 wuv = buv + (warp - 0.5) * 0.22;

    // Large, slow ink pools spreading across several cells.
    float pool = smoothstep(0.46, 0.88, fbm(wuv * 2.6 + vec2(2.4, 7.9)));
    tone *= 1.0 - pool * 0.16;

    // Smaller blooms and wet, uneven edges layered on top.
    float bloom = smoothstep(0.52, 0.90, fbm(wuv * 5.6 + vec2(9.1, 1.3)));
    tone *= 1.0 - bloom * 0.09;

    // A faint upward swell so the wash is not a perfectly clean ramp.
    float swell = smoothstep(0.50, 0.92, fbm(buv * 1.3 + vec2(8.3, 3.2)));
    tone += swell * 0.030;

    return mix(1.0, tone, wash_enabled * wash_gain);
}

void fragment() {
    vec2 uv = UV;
    vec2 p = uv - 0.5;

    float d = sd_round_box(p, vec2(0.5), 0.064);
    float aa = max(fwidth(d), 0.0001);
    float inside = 1.0 - smoothstep(-aa, aa, d);
    if (inside < 0.002) {
        discard;
    }

    float depth = -d;                 // 0 at the outer edge, 0.5 at the centre
    float edge_band = 1.0 - smoothstep(0.0, 0.060, depth);

    // ---- even, milky jade face --------------------------------------------
    vec3 color = jade_color.rgb;
    float cloud = fbm(uv * vec2(2.7, 3.2) + vec2(tile_seed * 17.0, tile_seed * 9.0));
    color *= 0.990 + cloud * 0.020;

    // broad, soft window-light specular.  Two lobes read as polished stone.
    float sheen_a = 1.0 - smoothstep(0.0, 1.0, length((uv - vec2(0.30, 0.235)) * vec2(0.92, 1.12)));
    float sheen_b = 1.0 - smoothstep(0.0, 0.58, length((uv - vec2(0.72, 0.78)) * vec2(1.55, 1.0)));
    color += sheen_color.rgb * pow(sheen_a, 1.7) * 0.115;
    color += sheen_color.rgb * sheen_b * 0.028;

    // warm bounce light from the gold frame
    color += vec3(0.035, 0.028, 0.010) * (uv.x * 0.55 + uv.y * 0.45);

    // ---- chamfer / bevel ---------------------------------------------------
    float light_side = clamp(0.56 - p.y * 0.95 - p.x * 0.38, 0.0, 1.0);
    float dark_side = clamp(0.34 + p.y * 0.95 + p.x * 0.38, 0.0, 1.0);

    color = mix(color, jade_edge.rgb, edge_band * 0.68);
    color += sheen_color.rgb * edge_band * light_side * 0.165;
    color *= 1.0 - edge_band * dark_side * 0.125;

    // crisp inner hairline where the flat face meets the chamfer
    float inner_line = 1.0 - smoothstep(0.0016, 0.0048, abs(depth - 0.046));
    color = mix(color, mix(jade_edge.rgb, sheen_color.rgb, 0.62), inner_line * 0.46);

    // broad window reflection: a very soft diagonal sheen, no stone veins
    float reflection = exp(-pow((uv.x * 0.44 + (1.0 - uv.y) * 0.56 - 0.22) * 5.2, 2.0));
    color += sheen_color.rgb * reflection * 0.022;

    // outer gold setting
    float gold_line = 1.0 - smoothstep(0.0010, 0.0038, abs(depth - 0.0095));
    float gold_strength = 0.26 + hover_amount * 0.42 + selected_amount * 0.62;
    color = mix(color, gold_color.rgb, gold_line * min(gold_strength, 0.98));

    // selected: a second, warmer inlay line
    float select_line = 1.0 - smoothstep(0.0013, 0.0042, abs(depth - 0.019));
    color = mix(color, vec3(1.000, 0.845, 0.465), select_line * selected_amount * 0.86);

    // selected: four small gold corner brackets, like a jeweller's setting
    vec2 c = abs(uv - 0.5) * 2.0;
    float v_line = 1.0 - smoothstep(0.008, 0.016, abs(c.x - 0.835));
    float v_zone = smoothstep(0.665, 0.705, c.y) * (1.0 - smoothstep(0.930, 0.965, c.y));
    float h_line = 1.0 - smoothstep(0.008, 0.016, abs(c.y - 0.835));
    float h_zone = smoothstep(0.665, 0.705, c.x) * (1.0 - smoothstep(0.930, 0.965, c.x));
    float bracket = max(v_line * v_zone, h_line * h_zone);
    color = mix(color, vec3(1.0, 0.875, 0.550), bracket * selected_amount * 0.84);

    // hover: a restrained warm internal lift
    color += vec3(0.095, 0.076, 0.030) * hover_amount * 0.18;

    // pressed flash: brief, soft white-gold bloom
    float flash_lobe = clamp(0.44 + (1.0 - length(p) * 1.35) * 0.56, 0.0, 1.0);
    color = mix(color, vec3(1.0, 0.985, 0.905), press_flash * flash_lobe * 0.72);

    // final very subtle top-down shading, keeping the face flat and calm
    color *= 1.0 - clamp(p.y, 0.0, 0.5) * 0.030;

    // diagonal ink wash tint (bare board only)
    color *= ink_wash(board_origin + uv * board_extent);

    COLOR = vec4(color, inside);
}
