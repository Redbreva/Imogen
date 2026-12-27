// What Imogen looks like: its own Metal shaders (Shaders.swift), translated. BBCGameKit/Web/page/render.js has the rest.
export const bloom = { threshold: 1.20, knee: 0.55, gain: 0.72 };
export const room = 0;                // the game makes its own echo
export const numbers = 32;            // this game's DungeonUniforms
export const softened = true;         // artwork squashed to fit is not sharpened, as it is in the other games
export const sharp = true;            // lettering too is unsmoothed in the BBC picture

const LIGHTS = `
#define lights u[5]
#define ambient u[6]
#define extraSky u[7]
#undef lightPos
#undef lightCol
#define lightPos(i) u[8 + (i)]
#define lightCol(i) u[20 + (i)]
`;

export const prefilter = `
uniform sampler2D src;
uniform vec4 p;
void main() {
  vec3 c = drawn(src, uv).rgb;
  float soft = clamp((dot(c, vec3(0.2126, 0.7152, 0.0722)) - p.x) / p.y, 0.0, 1.0);
  colour = vec4(c * soft * soft, 1.0);
}`;
export const down = `
uniform sampler2D src;
uniform vec4 p;
void main() {
  vec2 t = p.zw * 1.3;
  vec3 c = drawn(src, uv + t * vec2(-1, -1)).rgb + drawn(src, uv + t * vec2(1, -1)).rgb
         + drawn(src, uv + t * vec2(-1, 1)).rgb + drawn(src, uv + t * vec2(1, 1)).rgb;
  colour = vec4(drawn(src, uv).rgb * 0.25 + c * 0.1875, 1.0);
}`;
export const up = `
uniform sampler2D src;
uniform vec4 p;
void main() {
  vec2 t = p.zw * 1.4;
  vec3 c = drawn(src, uv + t * vec2(-1, -1)).rgb + drawn(src, uv + t * vec2(1, -1)).rgb
         + drawn(src, uv + t * vec2(-1, 1)).rgb + drawn(src, uv + t * vec2(1, 1)).rgb;
  colour = vec4(c * 0.25 * p.y, 1.0);
}`;

// Things in the room, lit by its torches, the spell and the glow around Imogen.
export const lit = LIGHTS + `
void main() {
  vec4 base = texture(art, uv) * col;
  colour = base;
  // The BBC picture, and anything that gives its own light.
  if (base.a < 0.01 || int(lights.y + 0.5) == 2 || more.w < 0.5) return;

  vec3 n = texture(normals, uv).xyz * 2.0 - 1.0;
  n.x *= more.x;
  n = normalize(vec3(n.xy * 0.92, max(0.28, n.z)));
  vec3 sum = base.rgb * (ambient.xyz + vec3(0.22, 0.20, 0.18) * max(dot(n, normalize(vec3(-0.24, 0.86, 0.45))), 0.0));
  int count = min(12, int(lights.x + 0.5));
  for (int i = 0; i < count; i++) {
    vec4 lp = lightPos(i);
    vec3 lc = lightCol(i).rgb * lp.w;
    vec2 to = lp.xy - at;
    float far = length(to);
    if (far > lp.z) continue;
    float att = 1.0 - far / lp.z;
    att *= att;
    vec3 l = normalize(vec3(to, 72.0));
    sum += base.rgb * lc * (clamp((dot(n, l) + 0.25) / 1.25, 0.0, 1.0) * 0.58 * att);
    float shine = pow(max(dot(n, normalize(l + vec3(0.0, 0.0, 1.0))), 0.0), 32.0) * more.z;
    sum += lc * shine * 0.75 * att * base.a;
  }
  sum += base.rgb * pow(1.0 - clamp(n.z, 0.0, 1.0), 2.8) * 0.14 * vec3(1.0, 0.88, 0.70);
  sum += base.rgb * more.y;
  colour = vec4(sum, base.a);
}`;

export const backdrop = `
#define arena u[2]
#define stone u[3]
` + LIGHTS + `
float rnd(vec2 p) {
  p = fract(p * vec2(127.1, 311.7));
  p += dot(p, p + 34.43);
  return fract(p.x * p.y);
}
float grain(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(rnd(i), rnd(i + vec2(1, 0)), f.x), mix(rnd(i + vec2(0, 1)), rnd(i + vec2(1, 1)), f.x), f.y);
}
float rough(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 4; i++) { v += a * grain(p); p *= 2.05; a *= 0.5; }
  return v;
}
void main() {
  vec2 ndc = vec2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0), w = cam.xy + ndc * cam.zw * 0.5;
  colour = vec4(0.0, 0.0, 0.0, 1.0);
  if (uv.x < arena.x || uv.x > arena.z || uv.y < arena.y || uv.y > arena.w || w.x < 0.0 || w.x > 640.0 || w.y < 0.0 || w.y > 512.0) return;
  if (int(params.z + 0.5) == 2) { colour.rgb = vec3(0.258, 0.982, 1.0); return; }     // the BBC picture's cyan

  // Blocks of stone, with mortar between.
  vec2 block = vec2(w.x * 0.022, w.y * 0.044);
  block = fract(vec2(block.x + mod(floor(block.y), 2.0) * 0.5, block.y));
  float mortar = min(min(block.x, 1.0 - block.x), min(block.y, 1.0 - block.y));
  float tex = rough(w * 0.038) * 0.65 + rough(w * 0.12) * 0.35;
  vec3 wall = stone.rgb * (0.42 + 0.36 * tex) * mix(0.68, 1.0, smoothstep(0.018, 0.08, mortar));
  // Pillars, 160 apart.
  float rib = abs(mod(w.x + 80.0, 160.0) - 80.0) / 15.0;
  wall *= 1.0 - 0.24 * exp(-rib * rib);
  // Two arched alcoves.
  float alcove = 0.0;
  for (int k = 0; k < 2; k++) {
    float dx = abs(w.x - (k == 0 ? ambient.w : extraSky.x)), dy = w.y - 295.0;
    bool arch = (dx < 34.0 && w.y > 210.0 && w.y < 340.0) || (dy > 0.0 && length(vec2(dx, dy - 45.0)) < 34.0);
    if (arch && dx < 34.0 && w.y < 385.0) alcove = max(alcove, mstep(34.0, 12.0, dx));
  }
  wall *= 1.0 - 0.26 * alcove;

  vec3 sum = wall * vec3(0.32, 0.30, 0.28);
  int count = min(12, int(lights.x + 0.5));
  for (int i = 0; i < count; i++) {
    vec4 lp = lightPos(i);
    float far = length(w - lp.xy);
    if (far < lp.z * 1.1) sum += wall * lightCol(i).rgb * lp.w * pow(max(0.0, 1.0 - far / (lp.z * 1.1)), 2.2) * 0.65;
  }
  colour.rgb = sum;
}`;

export const composite = `void main() {
  if (int(a.x + 0.5) == 2) { colour = vec4(clamp(drawn(scene, uv).rgb, 0.0, 1.0) * a.w, 1.0); return; }    // the BBC picture, exactly as drawn
  vec3 col = aces(drawn(scene, uv).rgb + drawn(bloom, uv).rgb * a.y + flash.rgb);
  col *= mix(0.94, 1.0, mstep(1.40, 0.42, length(uv - 0.5) * 1.35));
  colour = vec4(col * a.w, 1.0);
}`;
