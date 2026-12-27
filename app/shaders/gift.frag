#version 460 core
// One small 3D scene, drawn dot by dot: a heart, a gift box or a moon and star
// above a dark polished floor.
//  - physically based metal and lacquer (GGX)      - soft shadows from one key light
//  - light from a painted sky all around (as HDRI) - the floor mirrors the scene
//  - lit haze                                      - sparks
//  - filmic tone curve and colour grade at the end
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 uSize;
uniform float uTime;
uniform float uShape; // 0 heart, 1 gift, 2 moon
uniform vec2 uTurn;   // where the finger pushed it
uniform vec3 uTint;
out vec4 frag;

const float FLOOR = -1.15;
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }

float heart(vec3 p) {
  p.y -= .12;
  p.z *= 1.55 + .25 * p.y;
  float x = sqrt(p.x * p.x + .006);
  p.y = p.y * 1.12 - x * sqrt(max(0., 1.75 - x)) * .52 + .1;
  float beat = 1. + .035 * pow(max(0., sin(uTime * 4.2)), 8.);
  return (length(vec3(x, p.y, p.z)) - .92 * beat) * .5;
}
float box(vec3 p, vec3 b, float r) { vec3 q = abs(p) - b + r; return length(max(q, 0.)) + min(max(q.x, max(q.y, q.z)), 0.) - r; }
float ring(vec3 p, vec2 t) { return length(vec2(length(p.xy) - t.x, p.z)) - t.y; }
// x: distance, y: material (0 lacquer, 1 gold)
vec2 gift(vec3 p) {
  float b = box(p + vec3(0, .25, 0), vec3(.78, .6, .78), .06);
  float lid = box(p - vec3(0, .42, 0), vec3(.86, .15, .86), .05);
  float rib = min(box(p + vec3(0, .1, 0), vec3(.15, .69, .885), .03), box(p + vec3(0, .1, 0), vec3(.885, .69, .15), .03));
  vec3 q = p - vec3(0, .8, 0); q.x = abs(q.x) - .27; q.xy = rot(.55) * q.xy;
  rib = min(rib, ring(q * vec3(1., 1.35, 1.), vec2(.22, .07)) * .7);
  float d = min(b, lid);
  return d < rib ? vec2(d, 0.) : vec2(rib, 1.);
}
vec2 moon(vec3 p) {
  float d = max(length(p * vec3(1., 1., 1.5)) - .98, -(length((p - vec3(.5, .22, 0.)) * vec3(1., 1., .6)) - .8)) * .62;
  vec3 q = p - vec3(.55, .28, 0.);
  float a = atan(q.x, q.y), k = 6.28318 / 5.; a = mod(a + k * .5, k) - k * .5;
  float r = length(q.xy); vec2 s = r * vec2(sin(abs(a)), cos(a));
  float st = dot(s - vec2(0., .36), normalize(vec2(.72, .5)));
  st = max(st + abs(q.z) * .8, abs(q.z) - .14) * .7;
  return d < st ? vec2(d, 1.) : vec2(st, 0.);
}
vec3 pose(vec3 p) {
  p.y -= .06 * sin(uTime * 1.3);
  float sway = uShape == 1. ? uTime * .35 + .6 : .45 * sin(uTime * .7);
  p.xz = rot(sway + uTurn.x) * p.xz;
  p.yz = rot(uTurn.y) * p.yz;
  return p;
}
vec2 map(vec3 p) {
  p = pose(p);
  float around = length(p) - 1.45;
  if (around > .4) return vec2(around, 0.); // far away the ball around it is enough
  return uShape < .5 ? vec2(heart(p), 0.) : uShape < 1.5 ? gift(p) : moon(p);
}
// The scene is written so that each part appears once in the program. Written
// out twice it grew so large that a phone's graphics driver could give up.
vec3 normal(vec3 p) {
  vec3 n = vec3(0.);
  for (int i = 0; i < 4; i++) {
    float f = float(i);
    vec3 e = vec3(f < .5 || f > 2.5 ? 1. : -1., f > 1.5 ? 1. : -1., mod(f, 2.) > .5 ? 1. : -1.);
    n += e * map(p + e * .002).x;
  }
  return normalize(n);
}
const vec3 KEY = vec3(.52, .74, -.43);
// The painted room: warm window, cool window, soft glow from below.
vec3 sky(vec3 d, float rough) {
  float k = mix(60., 5., rough);
  vec3 c = mix(vec3(.022, .014, .045), vec3(.085, .045, .12), smoothstep(-.3, .9, d.y));
  c += vec3(3.4, 2.5, 1.7) * pow(max(0., dot(d, KEY)), k) * mix(1., .45, rough);
  c += vec3(.5, .8, 1.6) * pow(max(0., dot(d, normalize(vec3(-.85, .25, -.35)))), k * .5) * .75;
  c += uTint * .22 * pow(max(0., dot(d, normalize(vec3(.2, .1, 1.)))), 3.);
  return c;
}
float march(vec3 o, vec3 d, float far, out float mat) {
  float t = 0.; mat = 0.;
  // Nothing outside the ball needs a step.
  float b = dot(o, d), c = dot(o, o) - 2.6, h = b * b - c;
  if (h < 0.) return -1.;
  t = max(0., -b - sqrt(h)); float end = min(far, -b + sqrt(h));
  for (int i = 0; i < 56; i++) {
    vec2 m = map(o + d * t);
    if (m.x < .002) { mat = m.y; return t; }
    t += m.x;
    if (t > end) break;
  }
  return -1.;
}
float shadow(vec3 o, vec3 d) {
  float r = 1., t = .04;
  for (int i = 0; i < 18; i++) {
    float h = map(o + d * t).x;
    r = min(r, 9. * h / t); // wider the further it falls
    t += clamp(h, .04, .3);
    if (r < .01 || t > 3.4) break;
  }
  r = clamp(r, 0., 1.);
  return r * r * (3. - 2. * r);
}
vec3 lit(vec3 p, vec3 v, vec3 n, float mat) {
  float metal = mat, rough = mat > .5 ? .24 : .3;
  vec3 base = mat > .5 ? vec3(1., .72, .3) : uTint, f0 = mix(vec3(.05), base, metal);
  vec3 h = normalize(KEY - v), r = reflect(v, n);
  float nl = max(0., dot(n, KEY)), nv = max(.02, dot(n, -v)), nh = max(0., dot(n, h)), a = rough * rough, a2 = a * a;
  float q = nh * nh * (a2 - 1.) + 1., D = a2 / (3.1416 * q * q), k = (rough + 1.) * (rough + 1.) / 8.;
  float G = nl / (nl * (1. - k) + k) * nv / (nv * (1. - k) + k);
  vec3 F = f0 + (1. - f0) * pow(1. - max(0., dot(h, -v)), 5.);
  float sh = nl > 0. ? shadow(p + n * .02, KEY) : 0., ao = clamp(.4 + 2.2 * map(p + n * .25).x, 0., 1.);
  vec3 col = (base * (1. - metal) * (1. - F) / 3.1416 + D * G * F / max(.001, 4. * nl * nv)) * nl * sh * vec3(1., .9, .76) * 4.6;
  vec3 Fe = f0 + (max(vec3(1. - rough), f0) - f0) * pow(1. - nv, 5.);
  col += (base * (1. - metal) * sky(n, 1.) * .8 + sky(r, rough) * Fe) * ao;
  col += base * metal * (.16 + .2 * max(0., n.y * .5 + .5)); // gold keeps its glow in the dark room
  // Lacquer has a clear coat, and light leaks through its thin edges.
  if (mat < .5) col += sky(r, .04) * (.04 + .5 * pow(1. - nv, 5.)) * ao + base * base * pow(1. - nv, 2.5) * .22;
  return col;
}
float haze(vec3 o, vec3 d, float t) {
  // A few steps through the lit air, each a little off so no bands show.
  float s = 0., j = hash(gl_FragCoord.xy + fract(uTime) * 61.), st = min(t, 7.) / 7.;
  for (int i = 0; i < 7; i++) {
    vec3 p = o + d * st * (float(i) + j);
    float beam = exp(-3.2 * abs(length(cross(p - vec3(0., .2, 0.), KEY)) - .55)), low = exp(-1.4 * (p.y - FLOOR));
    s += (beam * .85 + low * .4) * (.75 + .25 * sin(p.x * 3. + uTime * .5) * sin(p.z * 2.6 - uTime * .4)) * st;
  }
  return s;
}
void main() {
  vec2 px = FlutterFragCoord().xy, uv = (px * 2. - uSize) / min(uSize.x, uSize.y);
  uv.y = -uv.y;
  vec3 o = vec3(0., .45, -4.6), d = normalize(vec3(uv.x * .9, uv.y * .9 - .16, 2.3));
  float tf = d.y < 0. ? (FLOOR - o.y) / d.y : 1e4, depth = 20., mirror = 0.;
  vec3 far = sky(d, 1.) * .55, col = far, own = vec3(0.), ro = o, rd = d;
  // First what the eye sees; if that is the floor, once more for what it mirrors.
  for (int pass = 0; pass < 2; pass++) {
    float mat, t = march(ro, rd, pass == 0 ? 20. : 8., mat);
    if (t > 0. && (pass == 1 || t < tf)) {
      vec3 p = ro + rd * t;
      col = lit(p, rd, normal(p), mat) * (pass == 1 ? exp(-t * .28) : 1.);
      if (pass == 0) depth = t;
      break;
    }
    if (pass == 1) { col = sky(rd, .35); break; }
    if (tf >= 40.) break;
    vec3 p = o + d * tf, n = vec3(0., 1., 0.); depth = tf;
    float grain = hash(floor(p.xz * 90.)) * .5; // a floor is never a perfect mirror
    n = normalize(n + vec3(sin(p.x * 7. + p.z * 3.) * .012, 0., cos(p.z * 8. - p.x * 2.) * .012));
    float F = .06 + .94 * pow(1. - max(0., -d.y), 5.);
    mirror = clamp(F * 1.9 + .16, 0., .85);
    own = vec3(.05, .032, .075) * (1.4 + grain * .2) * (.35 + 2.2 * shadow(p + vec3(0., .01, 0.), KEY));
    ro = p; rd = reflect(d, n);
  }
  if (mirror > 0.) col = mix(far, mix(own, col, mirror), exp(-.035 * tf * tf * .35));
  float hz = haze(o, d, depth);
  col = mix(col, col * .82, clamp(hz * .2, 0., 1.)) + (vec3(1., .72, .5) * .7 + uTint * .3) * hz * .02;
  // Glow of the thing itself, as from a bright lens.
  col += uTint * .035 * exp(-1.7 * length(uv - vec2(0., .02)));
  for (int i = 0; i < 22; i++) {
    float f = float(i), s1 = hash(vec2(f, 1.)), s2 = hash(vec2(f, 2.)), s3 = hash(vec2(f, 3.));
    float v = fract(s2 + uTime * (.03 + .05 * s3));
    vec2 q = vec2((s1 * 2. - 1.) * 1.25 + sin(uTime * .6 + f) * .08, v * 2.6 - 1.2);
    float l = length((uv - q) * vec2(1., 1.)), sz = .006 + .012 * s3;
    float tw = .5 + .5 * sin(uTime * (2. + 3. * s1) + f * 2.);
    col += mix(vec3(1., .8, .5), vec3(1., .5, .65), s2) * (smoothstep(sz, 0., l) * 1.6 + .0009 / (l * l + .002)) * tw * sin(3.1416 * v) * .8;
  }
  col *= 1.12;
  col = clamp((col * (2.51 * col + .03)) / (col * (2.43 * col + .59) + .14), 0., 1.); // ACES
  col = pow(col, vec3(1. / 2.2));
  col = mix(vec3(dot(col, vec3(.3, .59, .11))), col, 1.12);
  col += vec3(-.012, -.004, .022) * (1. - col) + vec3(.02, .008, -.016) * col; // cool shadows, warm lights
  col *= 1. - .28 * pow(length(uv * .55), 2.4);
  frag = vec4(clamp(col, 0., 1.), 1.);
}
