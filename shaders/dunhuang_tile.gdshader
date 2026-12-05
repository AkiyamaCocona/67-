shader_type canvas_item;
render_mode blend_mix;

// ---------------------------------------------------------------------------
//  Hand-painted Dunhuang mural tile.
//
//  Two interlocking faces alternate like a caisson ceiling:
//    * light squares: aged chalk plaster with a malachite lotus medallion
//    * dark squares:  earth-red ground with an azurite diamond lattice
//  Both carry the mineral palette, gold hairlines, 联珠 bead rings and a worn
//  plaster surface so the board reads as a painted mural rather than plastic.
// ---------------------------------------------------------------------------

uniform vec4 ground_color   : source_color = vec4(0.918, 0.847, 0.698, 1.0);
uniform vec4 ground_shadow  : source_color = vec4(0.690, 0.545, 0.380, 1.0);
uniform vec4 border_color   : source_color = vec4(0.278, 0.161, 0.102, 1.0);
uniform vec4 line_color     : source_color = vec4(0.788, 0.627, 0.298, 1.0);
uniform vec4 motif_a        : source_color = vec4(0.310, 0.545, 0.435, 1.0);
uniform vec4 motif_b        : source_color = vec4(0.180, 0.400, 0.490, 1.0);
uniform vec4 accent_color   : source_color = vec4(0.827, 0.600, 0.250, 1.0);
uniform vec4 cream_color    : source_color = vec4(0.949, 0.886, 0.741, 1.0);

uniform float motif_mode : hint_range(0.0, 1.0) = 0.0;   // 0 lotus, 1 lattice
uniform float tile_seed = 0.0;
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float selected_amount : hint_range(0.0, 1.0) = 0.0;
uniform float press_flash : hint_range(0.0, 1.0) = 0.0;

// Kept in the shared uniform block so board code can drive both shader styles.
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
    for (int i = 0; i < 4; i++) {
        value += amplitude * vnoise(p);
        p = vec2(p.x * 1.63 - p.y * 1.17, p.x * 1.17 + p.y * 1.63);
        p += vec2(2.7, 5.1);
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

// 联珠 bead ring: beads evenly spaced on a circle in motif space.
float bead_ring(vec2 p, float radius, float count, float bead_size) {
    float rr = length(p);
    float ang = atan(p.y, p.x);
    float arc = (fract(ang / TAU * count) - 0.5) * (TAU / count) * radius;
    float d = length(vec2(rr - radius, arc));
    return 1.0 - smoothstep(bead_size * 0.72, bead_size, d);
}

// A painted lotus rosette with an outer bead ring and four ruyi corners.
void lotus_motif(vec2 p, float seed, inout vec3 col) {
    float sector = TAU / 8.0;
    float ang = atan(p.y, p.x);
    float a0 = floor((ang + sector * 0.5) / sector) * sector;

    // eight broad malachite petals
    vec2 q = rot(p, -a0);
    float pd = sd_ellipse(q - vec2(0.430, 0.0), vec2(0.300, 0.152));
    float petal = 1.0 - smoothstep(-0.007, 0.007, pd);
    vec3 petal_col = motif_a.rgb * (0.90 + 0.16 * fbm(p * 6.0 + seed));
    col = mix(col, petal_col, petal * 0.94);
    float petal_rim = 1.0 - smoothstep(0.006, 0.020, abs(pd + 0.004));
    col = mix(col, cream_color.rgb, petal_rim * 0.30);
    col = mix(col, border_color.rgb, petal_rim * 0.16);

    // eight inner petals offset by half a sector, in ochre
    float a1 = a0 + sector * 0.5;
    vec2 q2 = rot(p, -a1);
    float pd2 = sd_ellipse(q2 - vec2(0.285, 0.0), vec2(0.198, 0.092));
    float petal2 = 1.0 - smoothstep(-0.006, 0.006, pd2);
    col = mix(col, accent_color.rgb, petal2 * 0.90);
    float petal2_rim = 1.0 - smoothstep(0.005, 0.017, abs(pd2 + 0.003));
    col = mix(col, cream_color.rgb, petal2_rim * 0.38);

    // seed pod
    float rr = length(p);
    float disc = 1.0 - smoothstep(0.215, 0.228, rr);
    col = mix(col, cream_color.rgb, disc * 0.92);
    col = mix(col, border_color.rgb, disc * 0.10);
    float disc_in = 1.0 - smoothstep(0.150, 0.163, rr);
    col = mix(col, accent_color.rgb, disc_in * 0.90);
    float centre = 1.0 - smoothstep(0.058, 0.072, rr);
    col = mix(col, cream_color.rgb, centre);
    col = mix(col, border_color.rgb, centre * 0.18);

    // eight tiny seeds ring the pod
    col = mix(col, border_color.rgb, bead_ring(p, 0.183, 8.0, 0.036) * 0.72);

    // outer 联珠 ring
    float beads = bead_ring(p, 0.865, 20.0, 0.050);
    col = mix(col, border_color.rgb, beads * 0.55);
    col = mix(col, line_color.rgb, beads * 0.72);

    // ruyi corners: paired gold arcs tucked into each corner
    vec2 ap = abs(p);
    float corner_d = length(ap - vec2(0.760, 0.760));
    float gate = smoothstep(0.520, 0.620, max(ap.x, ap.y));
    float corner_arc = 1.0 - smoothstep(0.010, 0.022, abs(corner_d - 0.175));
    col = mix(col, line_color.rgb, corner_arc * gate * 0.40);
    float corner_arc2 = 1.0 - smoothstep(0.008, 0.018, abs(corner_d - 0.108));
    col = mix(col, motif_b.rgb, corner_arc2 * gate * 0.34);

    // a slim blue circle behind the rosette ties it to the lattice squares
    float halo = 1.0 - smoothstep(0.007, 0.015, abs(rr - 0.955));
    col = mix(col, motif_b.rgb, halo * 0.30);
}

// An azurite diamond lattice with a gold-beaded roundel at its heart.
void lattice_motif(vec2 p, float seed, inout vec3 col) {
    vec2 lq = rot(p, PI * 0.25) * 2.15;
    vec2 cell = floor(lq);
    vec2 lf = fract(lq) - 0.5;
    float mx = max(abs(lf.x), abs(lf.y));

    // alternating mineral glazes in the diamond cells
    float alt = mod(cell.x + cell.y, 2.0);
    vec3 cell_tint = mix(motif_a.rgb, motif_b.rgb, alt);
    float interior = 1.0 - smoothstep(0.430, 0.480, mx);
    col = mix(col, cell_tint, interior * 0.10);

    // dark under-stroke then a bright gold line along each diamond edge
    float lattice_dark = smoothstep(0.402, 0.462, mx);
    col = mix(col, border_color.rgb, lattice_dark * 0.72);
    float lattice_line = smoothstep(0.452, 0.492, mx);
    col = mix(col, line_color.rgb * (0.86 + 0.22 * fbm(p * 7.0 + seed)), lattice_line * 0.95);

    // a cream bead at every lattice crossing
    float dot_d = length(lf);
    float dot_mask = 1.0 - smoothstep(0.055, 0.080, dot_d);
    col = mix(col, cream_color.rgb, dot_mask * 0.88);
    float dot_core = 1.0 - smoothstep(0.020, 0.034, dot_d);
    col = mix(col, accent_color.rgb, dot_core * 0.88);

    // deep azurite roundel: a vivid medallion against the red ground
    float rr = length(p);
    float disc = 1.0 - smoothstep(0.355, 0.385, rr);
    vec3 disc_col = mix(motif_b.rgb * 0.78, border_color.rgb, 0.18);
    col = mix(col, disc_col, disc * 0.96);

    float ring_outer = 1.0 - smoothstep(0.011, 0.023, abs(rr - 0.380));
    col = mix(col, line_color.rgb, ring_outer * 0.95);
    float ring_beads = bead_ring(p, 0.445, 16.0, 0.044);
    col = mix(col, border_color.rgb, ring_beads * 0.55);
    col = mix(col, cream_color.rgb, ring_beads * 0.82);

    // four-petal blossom inside the roundel
    float fsec = TAU / 4.0;
    float fang = atan(p.y, p.x);
    float fa = floor((fang + fsec * 0.5) / fsec) * fsec;
    vec2 fq = rot(p, -fa);
    float fd = sd_ellipse(fq - vec2(0.165, 0.0), vec2(0.185, 0.130));
    float flower = 1.0 - smoothstep(-0.006, 0.006, fd);
    col = mix(col, motif_a.rgb, flower * 0.95);
    float fd2 = sd_ellipse(fq - vec2(0.140, 0.0), vec2(0.098, 0.060));
    col = mix(col, accent_color.rgb, (1.0 - smoothstep(-0.005, 0.005, fd2)) * 0.92);
    float core = 1.0 - smoothstep(0.072, 0.086, rr);
    col = mix(col, cream_color.rgb, core);
    col = mix(col, border_color.rgb, core * 0.14);

    // four small gold corner diamonds
    vec2 ap = abs(p);
    float cd = abs(ap.x - 0.705) + abs(ap.y - 0.705);
    float diamond = 1.0 - smoothstep(0.055, 0.080, cd);
    col = mix(col, line_color.rgb, diamond * 0.55);
}

void fragment() {
    vec2 uv = UV;
    vec2 p = uv - 0.5;

    float d = sd_round_box(p, vec2(0.5), 0.058);
    float aa = max(fwidth(d), 0.0001);
    float inside = 1.0 - smoothstep(-aa, aa, d);
    if (inside < 0.002) {
        discard;
    }

    float depth = -d;  // 0 at the painted edge, 0.5 at the centre
    float edge_band = 1.0 - smoothstep(0.045, 0.066, depth);

    // ---- aged mineral ground ----------------------------------------------
    vec3 col = ground_color.rgb;
    float grain = fbm(uv * 5.0 + vec2(tile_seed * 13.0, tile_seed * 7.0));
    float fine = vnoise(uv * 92.0 + tile_seed * 31.0);
    col *= 0.930 + grain * 0.130;
    col += (fine - 0.5) * 0.038;

    float pool = smoothstep(0.55, 0.88, fbm(uv * 2.5 + vec2(tile_seed * 5.0, 3.0)));
    col = mix(col, ground_shadow.rgb, pool * 0.15);

    // hairline crackle of old plaster
    float crack = 1.0 - smoothstep(0.0, 0.010, abs(fbm(uv * 9.0 + tile_seed * 3.0) - 0.5));
    col = mix(col, ground_shadow.rgb * 0.80, crack * 0.10);

    // ---- painted border ----------------------------------------------------
    col = mix(col, border_color.rgb, edge_band * 0.90);
    float outer_rim = 1.0 - smoothstep(0.0, 0.010, depth);
    col = mix(col, border_color.rgb * 0.55, outer_rim * 0.85);

    float gold_line = 1.0 - smoothstep(0.0014, 0.0038, abs(depth - 0.064));
    col = mix(col, line_color.rgb, gold_line * 0.88);
    float cream_line = 1.0 - smoothstep(0.0010, 0.0028, abs(depth - 0.077));
    col = mix(col, cream_color.rgb, cream_line * 0.42);

    float lip_light = clamp(0.56 - p.y - p.x * 0.34, 0.0, 1.0);
    col += cream_color.rgb * edge_band * lip_light * 0.085;
    col *= 1.0 - edge_band * 0.05;

    // chipped pigment along the border
    float chip = smoothstep(0.86, 0.94, vnoise(vec2(atan(p.y, p.x) * 90.0, tile_seed * 9.0)));
    col = mix(col, ground_shadow.rgb, chip * edge_band * 0.28);

    // ---- motif zone --------------------------------------------------------
    vec2 mp = (uv - 0.5) / 0.415;
    vec2 warp = vec2(
        fbm(uv * 3.1 + tile_seed * 4.0),
        fbm(uv * 3.1 + vec2(7.3, 2.1) + tile_seed * 4.0)
    ) - 0.5;
    mp += warp * 0.030;

    if (motif_mode < 0.5) {
        lotus_motif(mp, tile_seed, col);
    } else {
        lattice_motif(mp, tile_seed, col);
    }

    // ---- interaction -------------------------------------------------------
    col += vec3(0.095, 0.070, 0.026) * hover_amount * 0.20;

    float select_band = 1.0 - smoothstep(0.0020, 0.0052, abs(depth - 0.088));
    col = mix(col, vec3(1.000, 0.882, 0.545), select_band * selected_amount * 0.68);

    float select_rim = 1.0 - smoothstep(0.0014, 0.0040, abs(depth - 0.052));
    col = mix(col, vec3(1.000, 0.910, 0.620),
        select_rim * (selected_amount * 0.62 + hover_amount * 0.30));

    float flash_lobe = clamp(0.42 + (1.0 - length(p) * 1.30) * 0.58, 0.0, 1.0);
    col = mix(col, vec3(1.0, 0.958, 0.850), press_flash * flash_lobe * 0.62);

    // a faint vignette keeps every panel seated in the frame
    col *= 1.0 - smoothstep(0.26, 0.56, length(p)) * 0.07;

    COLOR = vec4(col, inside);
}
