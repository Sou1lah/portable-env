// opencode-extra wallpaper for the OpenCode desktop app.
// Source file: `bun run build` writes wallpaper.wgsl with the glyph table filled in.
// The host prepends its prelude (RuneShaderIn, u_rune, rune_sample, rune_param).
//
// It runs as one pass over the whole window. Pixels that match one of the app's
// background colors are treated as see-through and show the scene; which background a
// pixel matches tells the regions apart: the sidebar's color (bg-weak) gets the scene
// blurred, the main background gets it sharp, and the right panel (by its width) blurred.
// Text and controls are kept, on a soft backdrop of background color around them.
//
// Params (live uniform block):
//   0 main opacity   1 sidebar opacity   2 right panel opacity
//   3..5 bg-base   6..8 bg-weak   9..11 bg-strong (sRGB; bg-strong is not see-through)
//   12 sky type (0 vertical, 1 radial)   13..14 radial center   15..23 three sky stops
//   24..30 layer A: kind, r, g, b, size, speed, density   31..37 layer B
//   38..41 scene glass (unused)   42 text backdrop   43 blur radius (logical px)
//   44 tint on blurred regions   45 right panel width (logical px, 0 = none)

/*@GLYPHS@*/

const OCE_CELL: vec2<f32> = vec2<f32>(9.0, 15.0); // one 3x5 glyph scaled by 3, in logical px

fn oce_hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn oce_noise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    let a = oce_hash(i);
    let b = oce_hash(i + vec2<f32>(1.0, 0.0));
    let c = oce_hash(i + vec2<f32>(0.0, 1.0));
    let d = oce_hash(i + vec2<f32>(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

fn oce_fbm(p: vec2<f32>) -> f32 {
    var v = 0.0;
    var amp = 0.5;
    var q = p;
    for (var i = 0; i < 4; i = i + 1) {
        v = v + amp * oce_noise(q);
        q = q * 2.03 + vec2<f32>(17.0, 9.0);
        amp = amp * 0.5;
    }
    return v;
}

fn oce_srgb_to_linear(c: vec3<f32>) -> vec3<f32> {
    return pow(max(c, vec3<f32>(0.0)), vec3<f32>(2.2));
}

fn oce_p3(i: u32) -> vec3<f32> {
    return vec3<f32>(rune_param(i), rune_param(i + 1u), rune_param(i + 2u));
}

// 1.0 where the glyph for `level` (0 = blank .. 9 = densest) has a dot at `inner` (0..1).
fn oce_glyph_dot(level: i32, inner: vec2<f32>) -> f32 {
    let col = u32(clamp(floor(inner.x * 3.0), 0.0, 2.0));
    let row = u32(clamp(floor(inner.y * 5.0), 0.0, 4.0));
    // A function-local copy can be indexed at runtime; a module const may not be.
    var glyphs = OCE_GLYPHS;
    let bits = glyphs[clamp(level, 0, 9)];
    return f32((bits >> (14u - (row * 3u + col))) & 1u);
}

// 1 at or below `lo`, 0 at or above `hi`, smooth between (hi > lo). smoothstep with
// reversed edges is undefined on some GPUs, so falloffs use this instead.
fn oce_fall(hi: f32, lo: f32, x: f32) -> f32 {
    return 1.0 - smoothstep(lo, hi, x);
}

// A soft round dot of radius r at center c.
fn oce_dot(px: vec2<f32>, c: vec2<f32>, r: f32) -> f32 {
    return oce_fall(r, r * 0.35, length(px - c));
}

fn oce_sky(uv: vec2<f32>, aspect: f32) -> vec3<f32> {
    let s0 = oce_p3(15u);
    let s1 = oce_p3(18u);
    let s2 = oce_p3(21u);
    var t = uv.y;
    if (rune_param(12u) > 0.5) {
        let c = vec2<f32>(rune_param(13u), rune_param(14u));
        t = clamp(length((uv - c) * vec2<f32>(aspect, 1.0)) / 1.3, 0.0, 1.0);
    }
    if (t < 0.5) {
        return mix(s0, s1, t * 2.0);
    }
    return mix(s1, s2, (t - 0.5) * 2.0);
}

// One animated layer's coverage (0..1). `size`, `speed`, `density` scale the look.
fn oce_layer(kind: i32, px: vec2<f32>, view: vec2<f32>, t: f32, size: f32, speed: f32, density: f32) -> f32 {
    let uv = px / max(view, vec2<f32>(1.0));
    var out = 0.0;
    switch kind {
        case 1: { // stars
            let cell = floor(px / 34.0);
            let r = oce_hash(cell);
            if (r > 0.18 * density) { return 0.0; }
            let c = (cell + vec2<f32>(0.2 + 0.6 * oce_hash(cell + 7.0), 0.2 + 0.6 * oce_hash(cell + 13.0))) * 34.0;
            let tw = 0.5 + 0.5 * sin(t * speed * (1.0 + 2.5 * oce_hash(cell + 3.0)) + r * 60.0);
            out = oce_dot(px, c, (1.0 + 1.4 * oce_hash(cell + 5.0)) * size) * (0.35 + 0.65 * tw);
        }
        case 2: { // snow
            let col = floor(px.x / 26.0);
            let fall = t * speed * (18.0 + 22.0 * oce_hash(vec2<f32>(col, 4.0)));
            let y = px.y - fall;
            let cell = vec2<f32>(col, floor(y / 30.0));
            if (oce_hash(cell) > 0.55 * density) { return 0.0; }
            let sway = sin(t * 0.8 + oce_hash(cell) * 6.28) * 5.0;
            let c = vec2<f32>((col + 0.5) * 26.0 + sway, (cell.y + 0.5) * 30.0 + fall);
            out = oce_dot(px, c, (1.2 + 1.6 * oce_hash(cell + 2.0)) * size) * 0.9;
        }
        case 3: { // rain
            let slant = px.x + px.y * 0.18;
            let col = floor(slant / 11.0);
            let fall = t * speed * (420.0 + 260.0 * oce_hash(vec2<f32>(col, 1.0)));
            let y = px.y + fall + oce_hash(vec2<f32>(col, 2.0)) * 900.0;
            let seg = fract(y / 140.0);
            let on = step(oce_hash(vec2<f32>(col, floor(y / 140.0))), 0.35 * density);
            let x = abs(fract(slant / 11.0) - 0.5) * 11.0;
            out = on * oce_fall(1.1 * size, 0.2, x) * smoothstep(0.0, 0.25, seg) * (1.0 - smoothstep(0.25, 0.3, seg)) * 0.55;
        }
        case 4: { // petals
            let col = floor(px.x / 70.0);
            let fall = t * speed * (16.0 + 14.0 * oce_hash(vec2<f32>(col, 9.0)));
            let y = px.y - fall;
            let cell = vec2<f32>(col, floor(y / 80.0));
            if (oce_hash(cell) > 0.5 * density) { return 0.0; }
            let ph = oce_hash(cell + 1.0) * 6.28;
            let c = vec2<f32>((col + 0.5) * 70.0 + sin(t * 0.6 + ph) * 22.0, (cell.y + 0.5) * 80.0 + fall);
            let a = t * 0.9 + ph;
            let d = px - c;
            let rd = vec2<f32>(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a));
            out = oce_fall(1.0, 0.6, length(rd / (vec2<f32>(5.5, 3.2) * size))) * 0.9;
        }
        case 5: { // fireflies / glowing blobs
            let cell = floor(px / 110.0);
            if (oce_hash(cell + 21.0) > 0.7 * density) { return 0.0; }
            let ph = oce_hash(cell) * 6.28;
            let c = (cell + 0.5 + 0.3 * vec2<f32>(sin(t * 0.35 * speed + ph), cos(t * 0.27 * speed + ph * 1.7))) * 110.0;
            let blink = smoothstep(0.2, 1.0, 0.5 + 0.5 * sin(t * 1.3 * speed + ph * 3.0));
            let d = length(px - c);
            out = (oce_fall(3.0 * size, 0.0, d) + 0.45 * oce_fall(12.0 * size, 0.0, d)) * blink;
        }
        case 6: { // bubbles rising
            let col = floor(px.x / 60.0);
            let rise = t * speed * (24.0 + 26.0 * oce_hash(vec2<f32>(col, 6.0)));
            let y = px.y + rise;
            let cell = vec2<f32>(col, floor(y / 90.0));
            if (oce_hash(cell) > 0.35 * density) { return 0.0; }
            let c = vec2<f32>((col + 0.5) * 60.0 + sin(t + oce_hash(cell) * 6.28) * 6.0, (cell.y + 0.5) * 90.0 - rise);
            let r = (2.5 + 3.5 * oce_hash(cell + 4.0)) * size;
            let d = abs(length(px - c) - r);
            out = oce_fall(1.2, 0.2, d) * 0.7;
        }
        case 7: { // lanterns drifting and bobbing
            let lane = floor(px.y / 120.0);
            let drift = t * speed * (8.0 + 6.0 * oce_hash(vec2<f32>(lane, 3.0)));
            let x = px.x - drift;
            let cell = vec2<f32>(floor(x / 160.0), lane);
            if (oce_hash(cell) > 0.6) { return 0.0; }
            let c = vec2<f32>((cell.x + 0.5) * 160.0 + drift, (lane + 0.5) * 120.0 + sin(t * 0.8 + oce_hash(cell) * 6.28) * 6.0);
            let d = length((px - c) / vec2<f32>(1.0, 1.25));
            let flicker = 0.85 + 0.15 * sin(t * 7.0 + oce_hash(cell) * 30.0);
            out = (oce_fall(7.0 * size, 5.0 * size, d) + 0.4 * oce_fall(26.0 * size, 0.0, d)) * flicker;
        }
        case 8: { // ripples
            let cell = floor(px / 180.0);
            if (oce_hash(cell) > 0.6) { return 0.0; }
            let c = (cell + 0.25 + 0.5 * vec2<f32>(oce_hash(cell + 1.0), oce_hash(cell + 2.0))) * 180.0;
            let period = 5.0 + 3.0 * oce_hash(cell + 3.0);
            let age = fract((t * speed + oce_hash(cell) * 10.0) / period);
            let r = age * 70.0 * size;
            let d = abs(length((px - c) / vec2<f32>(1.0, 0.55)) - r);
            out = oce_fall(1.6, 0.2, d) * (1.0 - age) * 0.8;
        }
        case 9: { // scanlines
            out = step(2.0, px.y - 3.0 * floor(px.y / 3.0)) * 0.35;
        }
        case 10: { // paper grain and browned edges
            let grain = oce_noise(px * 0.9) * 0.25;
            let e = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
            out = grain + oce_fall(0.12, 0.0, e) * 0.5;
        }
        case 11: { // clouds
            let n = oce_fbm(px * vec2<f32>(0.0028, 0.0055) + vec2<f32>(t * 0.012 * speed, 0.0));
            out = smoothstep(0.52, 0.8, n) * 0.85;
        }
        case 12: { // wave band along the bottom
            let h = view.y - 26.0 - 10.0 * sin(px.x * 0.0157 - t * 0.45 * speed) - 4.0 * sin(px.x * 0.041 + t * 0.8);
            out = smoothstep(h, h + 2.0, px.y) * 0.55;
        }
        case 13: { // shooting stars
            let period = 7.0 / speed;
            let k = floor(t / period);
            let age = fract(t / period);
            if (age > 0.18) { return 0.0; }
            let start = vec2<f32>(oce_hash(vec2<f32>(k, 1.0)), oce_hash(vec2<f32>(k, 2.0)) * 0.4) * view;
            let dir = normalize(vec2<f32>(1.0, 0.38));
            let head = start + dir * age * 4200.0;
            let rel = px - head;
            let along = dot(rel, -dir);
            let across = abs(dot(rel, vec2<f32>(-dir.y, dir.x)));
            out = oce_fall(1.4 * size, 0.0, across) * oce_fall(160.0, 0.0, along) * step(0.0, along);
        }
        case 14: { // light rays from the top
            let x = px.x + px.y * 0.35;
            let n = oce_noise(vec2<f32>(x * 0.006 + t * 0.03 * speed, 0.0));
            out = smoothstep(0.55, 0.9, n) * (1.0 - uv.y) * 0.45;
        }
        case 15: { // aurora band
            let w = sin(uv.x * 3.0 + t * 0.25 * speed + sin(uv.y * 4.0 + t * 0.18) * 1.5);
            out = smoothstep(0.2, 1.0, 1.0 - abs(uv.y - 0.32 - 0.12 * w) * 3.0) * 0.8;
        }
        case 16: { // ASCII plasma
            let cell = floor(px / OCE_CELL);
            let inner = fract(px / OCE_CELL);
            let p = cell * vec2<f32>(0.11, 0.19);
            let v = 0.5 + 0.25 * (sin(p.x + t * 0.6 * speed) + sin(p.y * 1.3 - t * 0.4 + sin(p.x * 0.7 + t * 0.3)));
            let level = i32(clamp(v, 0.0, 0.999) * 10.0);
            out = oce_glyph_dot(level, inner) * (0.3 + 0.6 * v);
        }
        case 17: { // ASCII rain
            let cell = floor(px / OCE_CELL);
            let inner = fract(px / OCE_CELL);
            if (oce_hash(vec2<f32>(cell.x, 7.0)) > density) { return 0.0; }
            let spd = (4.0 + 8.0 * oce_hash(vec2<f32>(cell.x, 1.0))) * speed;
            let rows = view.y / OCE_CELL.y + 16.0;
            let head = fract(t * spd / rows + oce_hash(vec2<f32>(cell.x, 2.0))) * rows;
            let behind = head - cell.y;
            if (behind < 0.0 || behind > 14.0) { return 0.0; }
            let flick = floor(t * 6.0 + oce_hash(cell) * 10.0);
            let level = 3 + i32(oce_hash(cell + flick) * 6.99);
            out = oce_glyph_dot(level, inner) * (1.0 - behind / 14.0);
        }
        case 18: { // crescent moon, top right
            let c = vec2<f32>(view.x * 0.82, view.y * 0.14);
            let r = 26.0 * size;
            let disc = oce_fall(r, r - 1.5, length(px - c));
            let bite = oce_fall(r * 0.9, r * 0.9 - 1.5, length(px - c - vec2<f32>(r * 0.45, -r * 0.3)));
            let glow = oce_fall(r * 3.0, r, length(px - c)) * 0.18;
            out = clamp(disc * (1.0 - bite) + glow, 0.0, 1.0);
        }
        default: { }
    }
    return out;
}

// The scene at a point: sky with both layers on top.
fn oce_scene(px: vec2<f32>, view: vec2<f32>, t: f32) -> vec3<f32> {
    let uv = px / max(view, vec2<f32>(1.0));
    var c = oce_sky(uv, view.x / max(view.y, 1.0));
    let ak = i32(rune_param(24u) + 0.5);
    let bk = i32(rune_param(31u) + 0.5);
    let a = oce_layer(ak, px, view, t, rune_param(28u), rune_param(29u), rune_param(30u));
    c = mix(c, oce_p3(25u), clamp(a, 0.0, 1.0));
    let b = oce_layer(bk, px, view, t, rune_param(35u), rune_param(36u), rune_param(37u));
    c = mix(c, oce_p3(32u), clamp(b, 0.0, 1.0));
    return c;
}

// Distance from a sampled color to a background color, in sRGB or linear (whichever is closer).
fn oce_dist(c: vec3<f32>, bg: vec3<f32>) -> f32 {
    return min(length(c - bg), length(c - oce_srgb_to_linear(bg)));
}

// 0 on any background pixel, 1 on text and controls.
fn oce_coverage(c: vec3<f32>) -> f32 {
    // Only the two plain backgrounds; bg-strong is used by cards and control tracks,
    // which must stay solid.
    let d = min(oce_dist(c, oce_p3(3u)), oce_dist(c, oce_p3(6u)));
    return smoothstep(0.025, 0.11, d);
}

// Average content coverage on a ring of 12 points `radius` logical px around uv.
fn oce_ring(uv: vec2<f32>, view: vec2<f32>, radius: f32) -> f32 {
    let r = radius / max(view, vec2<f32>(1.0));
    var sum = 0.0;
    for (var i = 0; i < 12; i = i + 1) {
        let a = f32(i) * 0.5235988 + radius * 0.37;
        sum = sum + oce_coverage(rune_sample(uv + vec2<f32>(cos(a), sin(a)) * r).rgb);
    }
    return sum / 12.0;
}

fn oce_blurred_scene(px: vec2<f32>, view: vec2<f32>, t: f32) -> vec3<f32> {
    let radius = max(rune_param(43u), 1.0);
    var acc = vec3<f32>(0.0);
    for (var j = 0; j < 25; j = j + 1) {
        let o = vec2<f32>(f32(j % 5) - 2.0, f32(j / 5) - 2.0) * (radius * 0.5);
        acc = acc + oce_scene(px + o, view, t);
    }
    return acc / 25.0;
}

@fragment
fn fs_main(frag: RuneShaderIn) -> @location(0) vec4<f32> {
    let src = rune_sample(frag.uv);
    let scale = max(u_rune.scale, 1.0);
    let view = u_rune.pixel_size / scale;
    let px = frag.uv * view;
    let t = u_rune.time;

    // Which region: the right panel by width, the sidebar by its background color.
    let base = oce_p3(3u);
    let weak = oce_p3(6u);
    let in_right = rune_param(45u) > 0.5 && px.x > view.x - rune_param(45u);
    let in_sidebar = !in_right && oce_dist(src.rgb, weak) < oce_dist(src.rgb, base);
    var opacity = rune_param(0u);
    var bg = base;
    if (in_right) {
        opacity = rune_param(2u);
    } else if (in_sidebar) {
        opacity = rune_param(1u);
        bg = weak;
    }
    opacity = clamp(opacity, 0.0, 1.0);
    if (opacity < 0.01) {
        return src;
    }

    // See-through: 0 on background pixels, 1 on text and controls.
    let cov = oce_coverage(src.rgb);
    if (cov > 0.999) {
        return src;
    }

    // Text backdrop: averaged coverage nearby, so it is a soft cloud, not copies of letters.
    let near = clamp((oce_ring(frag.uv, view, 4.0) + oce_ring(frag.uv, view, 7.0) * 0.8 + oce_ring(frag.uv, view, 11.0) * 0.6) * 1.6, 0.0, 1.0);

    var wall = vec3<f32>(0.0);
    if (in_right || in_sidebar) {
        wall = mix(oce_blurred_scene(px, view, t), bg, clamp(rune_param(44u), 0.0, 1.0));
    } else {
        wall = oce_scene(px, view, t);
    }
    wall = mix(wall, bg, clamp(near * rune_param(42u), 0.0, 1.0));

    let wall_space = select(oce_srgb_to_linear(wall), wall, u_rune.srgb_blend == 1u);
    let composed = mix(wall_space, src.rgb, cov);
    return vec4<f32>(mix(src.rgb, composed, opacity), src.a);
}
