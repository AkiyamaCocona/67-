shader_type canvas_item;

// ---------------------------------------------------------------------------
//  Procedural rice-paper + ink-wash backdrop.
//  No textures required: the mountains, mist, paper grain and sun are painted
//  entirely in the fragment shader so the scene can be dropped into any project.
// ---------------------------------------------------------------------------

uniform vec4 paper_warm : source_color = vec4(0.855, 0.815, 0.715, 1.0);
uniform vec4 paper_pale : source_color = vec4(0.952, 0.925, 0.840, 1.0);
uniform vec4 ink_deep   : source_color = vec4(0.075, 0.105, 0.095, 1.0);
uniform vec4 ink_soft   : source_color = vec4(0.235, 0.305, 0.270, 1.0);
uniform vec4 jade_wash  : source_color = vec4(0.345, 0.505, 0.420, 1.0);
uniform vec4 sun_red    : source_color = vec4(0.635, 0.245, 0.185, 1.0);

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
    for (int i = 0; i < 5; i++) {
        value += amplitude * vnoise(p);
        p = vec2(p.x * 1.62 - p.y * 1.18, p.x * 1.18 + p.y * 1.62);
        p += vec2(1.7, 4.3);
        amplitude *= 0.5;
    }
    return value;
}

// Ink mountain silhouette + wash.  Returns (silhouette, crest line, wash).
// p.y runs from 0 (top) to 1 (bottom).  The range rises toward the two screen
// edges, leaving the paper around the board calm while the sides feel framed.
vec4 mountain_layer(vec2 p, float seed, float base_y, float height, float rise) {
    float n1 = fbm(vec2(p.x * 2.6 + seed, seed * 1.1));
    float n2 = fbm(vec2(p.x * 6.4 + seed * 2.2, seed * 0.6 + 5.2));
    float n3 = vnoise(vec2(p.x * 31.0 + seed * 4.3, seed * 0.5));

    float side = clamp(smoothstep(0.42, 0.015, p.x) + smoothstep(1.18, 1.59, p.x), 0.0, 1.0);
    float peak_mod = 0.58 + 0.42 * fbm(vec2(p.x * 5.2 + seed * 1.9, 3.7 + seed));

    float top = base_y - height * (0.20 + 0.65 * n1) - side * rise * peak_mod;
    top += (n2 - 0.5) * 0.042 + (n3 - 0.5) * 0.010;

    float below = p.y - top;
    float body = smoothstep(-0.003, 0.009, below);

    // dark, crisp ridge line that fades into a soft transparent wash
    float crest = exp(-max(below, 0.0) * 185.0) * body;
    float wash = body * (0.35 + 0.65 * exp(-max(below, 0.0) * 5.2));

    float dry = fbm(vec2(p.x * 22.0 + seed * 3.0, p.y * 82.0 + seed));
    wash *= 0.70 + 0.42 * dry;

    return vec4(clamp(body, 0.0, 1.0), clamp(crest, 0.0, 1.0), clamp(wash, 0.0, 1.0), 0.0);
}

void fragment() {
    vec2 uv = UV;
    vec2 p = vec2(uv.x * 1.6, uv.y);

    // ---- rice paper --------------------------------------------------------
    float large_grain = fbm(p * 2.4 + vec2(3.1, 8.7));
    float fine_fiber  = vnoise(vec2(uv.x * 190.0, uv.y * 780.0)) * 0.55
                      + vnoise(vec2(uv.x * 760.0, uv.y * 92.0)) * 0.45;

    float radial = length((uv - vec2(0.42, 0.34)) * vec2(0.82, 1.06));
    vec3 color = mix(paper_pale.rgb, paper_warm.rgb, smoothstep(0.20, 0.92, radial));
    color *= 0.968 + large_grain * 0.060;
    color += (fine_fiber - 0.5) * 0.028;

    // warm light spilling in from the upper-left
    float daylight = exp(-length((uv - vec2(0.22, 0.10)) * vec2(0.72, 1.12)) * 4.4);
    color += vec3(0.095, 0.070, 0.032) * daylight;

    // faint damp ink blooms in the paper
    float bloom = smoothstep(0.56, 0.83, fbm(p * 3.1 + vec2(11.3, 2.9)));
    color = mix(color, ink_soft.rgb, bloom * 0.052);

    // ---- distant ink mountains --------------------------------------------
    vec4 m_far  = mountain_layer(p, 2.3, 0.800, 0.080, 0.100);
    vec4 m_mid  = mountain_layer(p, 7.9, 0.880, 0.080, 0.150);
    vec4 m_near = mountain_layer(p, 14.3, 0.960, 0.080, 0.225);

    float a_far = m_far.z * 0.170 + m_far.y * 0.160;
    color = mix(color, mix(ink_soft.rgb, jade_wash.rgb, 0.46), a_far);

    float a_mid = m_mid.z * 0.235 + m_mid.y * 0.220;
    color = mix(color, ink_soft.rgb, a_mid);

    float a_near = m_near.z * 0.330 + m_near.y * 0.300;
    color = mix(color, ink_deep.rgb, a_near);

    // dry-brush flecks inside the nearest ridge
    float brush = smoothstep(0.76, 0.91, vnoise(vec2(p.x * 138.0, p.y * 235.0) + vec2(4.0, 8.0)));
    color = mix(color, ink_deep.rgb, brush * m_near.x * 0.055);

    // ink pooling at the bottom of the nearest ridge
    float foot = smoothstep(0.84, 1.03, uv.y) * (0.30 + 0.40 * fbm(p * 8.5 + 6.0));
    color = mix(color, ink_deep.rgb, foot * 0.28);

    // ---- pale vermilion sun ------------------------------------------------
    float aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 0.000001);
    vec2 sun_uv = vec2(0.865, 0.170);
    float sun_d = length((uv - sun_uv) * vec2(aspect, 1.03));
    float sun_body = 1.0 - smoothstep(0.030, 0.039, sun_d);
    float sun_halo = exp(-sun_d * 18.0);
    float sun_grain = 0.86 + 0.14 * vnoise(uv * vec2(74.0, 96.0));
    color = mix(color, sun_red.rgb, sun_body * 0.24 * sun_grain + sun_halo * 0.036);

    // ---- drifting mist -----------------------------------------------------
    float mist_noise = fbm(vec2(p.x * 3.4 + TIME * 0.007, p.y * 13.0 - TIME * 0.003));
    float mist_band_a = smoothstep(0.48, 0.73, mist_noise)
                      * smoothstep(0.56, 0.72, uv.y)
                      * smoothstep(0.92, 0.78, uv.y);
    float mist_band_b = smoothstep(0.54, 0.78, fbm(vec2(p.x * 5.2, p.y * 22.0 + 8.0)));
    color = mix(color, paper_pale.rgb, mist_band_a * 0.18);
    color = mix(color, paper_pale.rgb, mist_band_b * smoothstep(0.60, 0.74, uv.y) * 0.09);

    // ---- ink flecks / splatter near the edges ------------------------------
    float fleck = smoothstep(0.900, 0.975, vnoise(p * vec2(58.0, 74.0) + vec2(9.0, 3.0)));
    float edge_gate = smoothstep(0.38, 0.18, abs(uv.x - 0.5));
    color = mix(color, ink_deep.rgb, fleck * edge_gate * 0.14);

    // ---- vignette and final paper warmth ----------------------------------
    float vignette = smoothstep(1.02, 0.34, length((uv - 0.5) * vec2(0.92, 1.02)));
    color *= mix(0.74, 1.0, vignette);
    color *= vec3(1.012, 1.000, 0.968);

    COLOR = vec4(color, 1.0);
}
