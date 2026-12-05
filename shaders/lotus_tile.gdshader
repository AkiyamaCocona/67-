shader_type canvas_item;
render_mode blend_mix;

// ---------------------------------------------------------------------------
//  Ink-lotus tile.
//
//  Four woodblock-style medallions cycle across the board:
//    0: fine line-work rosette (12 layered petals)
//    1: bold negative version of 0 (peach ground, black petals)
//    2: fine line-work rosette (8 broad lobes)
//    3: bold negative version of 2
//  Palette is deliberately reduced to warm paper + near-black ink so the board
//  reads like a printed Dunhuang tile sheet rather than a jewel box.
// ---------------------------------------------------------------------------

uniform vec4 paper_color  : source_color = vec4(0.965, 0.941, 0.882, 1.0);
uniform vec4 paper_shadow : source_color = vec4(0.820, 0.745, 0.610, 1.0);
uniform vec4 ink_color    : source_color = vec4(0.075, 0.060, 0.048, 1.0);
uniform float motif_index : hint_range(0.0, 3.0) = 0.0;
uniform float tile_seed = 0.0;
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float selected_amount : hint_range(0.0, 1.0) = 0.0;
uniform float press_flash : hint_range(0.0, 1.0) = 0.0;

// Kept in the shared uniform block so board code can drive every tile style.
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
        p = vec2(p.x * 1.61 - p.y * 1.19, p.x * 1.19 + p.y * 1.61);
        p += vec2(3.3, 4.7);
        amplitude *= 0.5;
    }
    return value;
}

float sd_round_box(vec2 p, vec2 half_size, float radius) {
    vec2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

float sd_ellipse(vec2 p, vec2 r) {
    return (length(p / r) - 1.0) * min(r.x, r.y);
}

vec2 rot(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// Antialiased line along a signed distance field.
float stroke(float sd, float w) {
    return 1.0 - smoothstep(w * 0.45, w, abs(sd));
}

float fill_inside(float sd, float softness) {
    return 1.0 - smoothstep(-softness, softness, sd);
}

float sd_capsule(vec2 p, float x0, float x1, float radius) {
    vec2 a = vec2(x0, 0.0);
    vec2 b = vec2(x1, 0.0);
    vec2 pa = p - a;
    vec2 ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - radius;
}

// ---------------------------------------------------------------------------
//  Motif 0 / 1 : twelve narrow layered petals with a small inner rosette.
// ---------------------------------------------------------------------------
void motif_twelve(vec2 p, float bold, inout vec3 col) {
    float sector = TAU / 12.0;
    float ang = atan(p.y, p.x);
    float a0 = floor((ang + sector * 0.5) / sector) * sector;
    vec2 q = rot(p, -a0);

    float sd_out = sd_ellipse(q - vec2(0.500, 0.0), vec2(0.300, 0.118));
    float sd_mid = sd_ellipse(q - vec2(0.500, 0.0), vec2(0.255, 0.100));
    float sd_in  = sd_ellipse(q - vec2(0.500, 0.0), vec2(0.210, 0.082));

    if (bold > 0.5) {
        col = mix(col, ink_color.rgb, fill_inside(sd_out, 0.004));
        col = mix(col, paper_color.rgb, stroke(sd_mid, 0.019));
        col = mix(col, paper_color.rgb, stroke(sd_in, 0.015));
    } else {
        col = mix(col, ink_color.rgb, stroke(sd_out, 0.014));
        col = mix(col, ink_color.rgb, stroke(sd_mid, 0.012));
        col = mix(col, ink_color.rgb, stroke(sd_in, 0.011));
    }

    // small pointed leaf tucked between neighbouring petals
    float a1 = a0 + sector * 0.5;
    vec2 qg = rot(p, -a1);
    float sd_leaf = sd_ellipse(qg - vec2(0.500, 0.0), vec2(0.062, 0.028));
    if (bold > 0.5) {
        col = mix(col, ink_color.rgb, fill_inside(sd_leaf, 0.003));
    } else {
        col = mix(col, ink_color.rgb, stroke(sd_leaf, 0.009));
    }

    // inner ring and eight-petal rosette
    float rr = length(p);
    col = mix(col, ink_color.rgb, stroke(rr - 0.352, 0.012));

    float s8 = TAU / 8.0;
    float a8 = floor((ang + s8 * 0.5) / s8) * s8;
    vec2 q8 = rot(p, -a8);
    float sd8 = sd_ellipse(q8 - vec2(0.185, 0.0), vec2(0.110, 0.060));
    if (bold > 0.5) {
        col = mix(col, ink_color.rgb, fill_inside(sd8, 0.003));
    } else {
        col = mix(col, ink_color.rgb, stroke(sd8, 0.010));
    }

    // clean punched heart instead of a tangle of tiny petals
    col = mix(col, paper_color.rgb, fill_inside(rr - 0.064, 0.003));
    col = mix(col, ink_color.rgb, stroke(rr - 0.064, 0.008));
    col = mix(col, ink_color.rgb, 1.0 - smoothstep(0.010, 0.018, rr));
}

// ---------------------------------------------------------------------------
//  Motif 2 / 3 : eight broad scalloped lobes around a beaded roundel.
// ---------------------------------------------------------------------------
void motif_eight(vec2 p, float bold, inout vec3 col) {
    float sector = TAU / 8.0;
    float ang = atan(p.y, p.x);
    float a0 = floor((ang + sector * 0.5) / sector) * sector + sector * 0.5;
    vec2 q = rot(p, -a0);

    float sdc = sd_capsule(q, 0.360, 0.700, 0.235);
    float sd_mid = sdc + 0.060;
    float sd_in  = sdc + 0.120;
    float sd_core = sdc + 0.175;

    if (bold > 0.5) {
        col = mix(col, ink_color.rgb, fill_inside(sdc, 0.004));
        col = mix(col, paper_color.rgb, stroke(sd_mid, 0.018));
        col = mix(col, paper_color.rgb, stroke(sd_in, 0.014));
    } else {
        col = mix(col, ink_color.rgb, stroke(sdc, 0.015));
        col = mix(col, ink_color.rgb, stroke(sd_mid, 0.012));
        col = mix(col, ink_color.rgb, stroke(sd_in, 0.011));
        col = mix(col, ink_color.rgb, stroke(sd_core, 0.010));
    }

    // central paper disc masks the petal bases
    float rr = length(p);
    col = mix(col, paper_color.rgb, fill_inside(rr - 0.360, 0.004));
    col = mix(col, ink_color.rgb, stroke(rr - 0.360, 0.014));

    // eight-petal inner flower
    float s8 = TAU / 8.0;
    float a8 = floor((ang + s8 * 0.5) / s8) * s8;
    vec2 q8 = rot(p, -a8);
    float sd8 = sd_ellipse(q8 - vec2(0.235, 0.0), vec2(0.110, 0.062));
    if (bold > 0.5) {
        col = mix(col, ink_color.rgb, fill_inside(sd8, 0.003));
    } else {
        col = mix(col, ink_color.rgb, stroke(sd8, 0.010));
    }

    // beaded heart
    float bead_ang = atan(p.y, p.x);
    float arc = (fract(bead_ang / TAU * 8.0) - 0.5) * (TAU / 8.0) * 0.130;
    float bead = 1.0 - smoothstep(0.020, 0.031, length(vec2(rr - 0.130, arc)));
    col = mix(col, ink_color.rgb, bead);
    col = mix(col, paper_color.rgb, fill_inside(rr - 0.046, 0.003));
    col = mix(col, ink_color.rgb, stroke(rr - 0.046, 0.008));
}

// ---------------------------------------------------------------------------
//  Corner cloud curls, mirrored into all four corners.
// ---------------------------------------------------------------------------
void corner_clouds(vec2 p, float bold, inout vec3 col) {
    vec2 ap = abs(p);
    float gate = smoothstep(0.500, 0.600, max(ap.x, ap.y));

    vec2 c0 = vec2(0.835, 0.835);
    vec2 c1 = vec2(0.705, 0.878);
    vec2 c2 = vec2(0.878, 0.705);
    float r0 = 0.150;
    float r1 = 0.086;
    float r2 = 0.086;

    if (bold > 0.5) {
        col = mix(col, ink_color.rgb, fill_inside(length(ap - c0) - r0, 0.004) * gate);
        col = mix(col, ink_color.rgb, fill_inside(length(ap - c1) - r1, 0.0035) * gate);
        col = mix(col, ink_color.rgb, fill_inside(length(ap - c2) - r2, 0.0035) * gate);
        col = mix(col, paper_color.rgb, stroke(length(ap - c0) - r0 * 0.58, 0.012) * gate);
        col = mix(col, paper_color.rgb, stroke(length(ap - c1) - r1 * 0.55, 0.010) * gate);
        col = mix(col, paper_color.rgb, stroke(length(ap - c2) - r2 * 0.55, 0.010) * gate);
        col = mix(col, paper_color.rgb, fill_inside(length(ap - c0) - 0.030, 0.003) * gate);
    } else {
        col = mix(col, ink_color.rgb, stroke(length(ap - c0) - r0, 0.019) * gate);
        col = mix(col, ink_color.rgb, stroke(length(ap - c1) - r1, 0.016) * gate);
        col = mix(col, ink_color.rgb, stroke(length(ap - c2) - r2, 0.016) * gate);
        col = mix(col, ink_color.rgb, stroke(length(ap - c0) - r0 * 0.55, 0.013) * gate);
        col = mix(col, ink_color.rgb, fill_inside(length(ap - c0) - 0.024, 0.003) * gate);
    }
}

void fragment() {
    vec2 uv = UV;
    vec2 p = uv - 0.5;

    float d = sd_round_box(p, vec2(0.5), 0.015);
    float aa = max(fwidth(d), 0.0001);
    float inside = 1.0 - smoothstep(-aa, aa, d);
    if (inside < 0.002) {
        discard;
    }

    float depth = -d;

    // ---- printed paper -----------------------------------------------------
    vec3 col = paper_color.rgb;
    float grain = fbm(uv * 6.0 + vec2(tile_seed * 11.0, tile_seed * 7.0));
    col *= 0.986 + grain * 0.030;
    col += (vnoise(uv * 132.0 + tile_seed * 23.0) - 0.5) * 0.016;

    float blot = smoothstep(0.56, 0.90, fbm(uv * 2.3 + vec2(tile_seed * 3.0, 4.0)));
    col = mix(col, paper_shadow.rgb, blot * 0.060);

    // subtle edge shading so the panels sit in the grid
    col *= 1.0 - (1.0 - smoothstep(0.0, 0.055, depth)) * 0.045;

    // ---- motifs ------------------------------------------------------------
    vec2 mp = (uv - 0.5) / 0.440;
    vec2 warp = vec2(
        fbm(uv * 3.4 + tile_seed * 5.0),
        fbm(uv * 3.4 + vec2(6.1, 2.7) + tile_seed * 5.0)
    ) - 0.5;
    mp += warp * 0.018;

    float mode = floor(motif_index + 0.5);
    float bold = step(0.5, mod(mode, 2.0));       // 1 and 3 are solid versions
    float family = step(1.5, mode);               // 2 and 3 use the broad lobes

    if (family < 0.5) {
        motif_twelve(mp, bold, col);
    } else {
        motif_eight(mp, bold, col);
    }
    corner_clouds(mp, bold, col);

    // ---- thin double rule around the panel --------------------------------
    float line_a = 1.0 - smoothstep(0.0022, 0.0052, abs(depth - 0.0085));
    float line_b = 1.0 - smoothstep(0.0018, 0.0045, abs(depth - 0.0220));
    col = mix(col, ink_color.rgb, line_a * 0.92);
    col = mix(col, ink_color.rgb, line_b * 0.86);

    // ---- interaction -------------------------------------------------------
    col += vec3(0.100, 0.074, 0.030) * hover_amount * 0.16;

    float select_band = 1.0 - smoothstep(0.0022, 0.0058, abs(depth - 0.040));
    col = mix(col, vec3(0.780, 0.610, 0.290),
        select_band * selected_amount * 0.72);

    float flash_lobe = clamp(0.44 + (1.0 - length(p) * 1.30) * 0.56, 0.0, 1.0);
    col = mix(col, vec3(1.0, 0.972, 0.890), press_flash * flash_lobe * 0.58);

    col *= 1.0 - smoothstep(0.28, 0.56, length(p)) * 0.035;

    COLOR = vec4(col, inside);
}
