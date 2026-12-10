(() => {
  'use strict';
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];

  /* ---------- damped wheel scrolling ---------- */
  // One animation loop drives everything, with time-based easing so the glide
  // feels the same at 60 and 120 Hz. Trackpads already scroll smoothly, so only
  // mouse-wheel notches are eased.
  let target = scrollY, cur = scrollY, gliding = false, trackpad = false, trackpadTimer = 0;
  const SCROLL_TAU = 0.09;
  const maxScroll = () => document.documentElement.scrollHeight - innerHeight;

  function stepScroll(dt) {
    if (!gliding) return;
    cur += (target - cur) * (1 - Math.exp(-dt / SCROLL_TAU));
    if (Math.abs(target - cur) < 0.4) { cur = target; gliding = false; }
    scrollTo(0, cur);
  }

  if (!reduce) {
    addEventListener('wheel', e => {
      if (e.ctrlKey || e.metaKey || Math.abs(e.deltaX) > Math.abs(e.deltaY)) return;
      if (e.target.closest && e.target.closest('textarea, .pane, .insp')) return;
      if (e.deltaMode === 0 && Math.abs(e.deltaY) < 30) trackpad = true;
      clearTimeout(trackpadTimer);
      trackpadTimer = setTimeout(() => { trackpad = false; }, 250);
      if (trackpad) return;
      e.preventDefault();
      const unit = e.deltaMode === 1 ? 32 : e.deltaMode === 2 ? innerHeight : 1;
      if (!gliding) cur = target = scrollY;
      target = clamp(target + e.deltaY * unit, 0, maxScroll());
      gliding = true;
    }, { passive: false });
    // keyboard, scrollbar drag and anchors scroll natively: take over from there
    addEventListener('keydown', () => { gliding = false; });
    addEventListener('scroll', () => { if (!gliding) target = cur = scrollY; }, { passive: true });
    $$('a[href^="#"]').forEach(a => a.addEventListener('click', e => {
      const el = $(a.getAttribute('href'));
      if (!el) return;
      e.preventDefault();
      cur = scrollY;
      target = clamp(el.getBoundingClientRect().top + scrollY, 0, maxScroll());
      history.replaceState(null, '', a.getAttribute('href'));
      gliding = true;
    }));
  }

  /* ---------- abstract prism: one fragment shader ---------- */
  const cv = $('#prism');
  const gl = cv.getContext('webgl', { antialias: false, alpha: false, powerPreference: 'high-performance' });
  const mouse = { x: .5, y: .5, sx: .5, sy: .5 };
  let sScroll = scrollY, W = innerWidth, H = innerHeight, U = {};
  const FRAG = `
precision highp float;
uniform vec2 uRes; uniform float uTime; uniform vec2 uMouse; uniform float uScroll;
uniform vec4 uB0, uB1;   // glass boxes: centre x, y (device px, y up), half w, half h
uniform vec2 uR;         // their corner radii
mat2 rot(float a){ float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

// kaleidoscopic fold: crystal facets, plus the distance to the nearest fold line
vec2 crystal(vec2 p, out float edge){
  edge = 1e3;
  for (int i = 0; i < 5; i++){
    p = abs(p) - vec2(.50, .20) * (.92 + .08 * sin(uTime * .15 + float(i) * 1.7));
    p *= rot(.62 + (uMouse.x - .5) * .5 + uScroll * .22 + float(i) * .06);
    edge = min(edge, abs(p.y));
  }
  return p;
}

// a white beam on the left that fans out the further right it travels
float lightAt(vec2 p, float spread){
  float w = .012 + max(p.x + .25, 0.) * (.03 + .115 * spread);
  float core = 1. - smoothstep(.45, 1., abs(p.y) / w);
  return core * smoothstep(-2.4, -.3, p.x) * (1. - smoothstep(.9, 2.2, p.x));
}

vec3 bg(vec2 fc){
  vec2 uv = (fc - .5 * uRes) / uRes.y;
  float ang = .60 + (uMouse.y - .5) * .18;               // bottom left to top right
  vec2 p = rot(ang) * (uv + vec2(.18, .30));
  float e;
  vec2 f = crystal(p * 1.15, e);

  // refraction: facets push each colour channel a different distance
  vec2 n = normalize(f + 1e-4) * (.5 + .5 * sin(length(f) * 3.2 + uTime * .2));
  float split = smoothstep(-.25, 1.1, p.x);
  float disp = (.07 + .09 * uScroll) * split;
  vec3 c;
  for (int i = 0; i < 3; i++){
    float k = float(i) - 1.;
    vec2 q = p + vec2(n.x * .03, n.y * disp) * k * 1.6;
    q.y += k * split * .12;
    c[i] = lightAt(q, 1.);
  }
  // spectral bands: warm colours ride the top of the fan, magenta and cyan the bottom
  float band = clamp(p.y / (.04 + max(p.x, 0.) * .22) * .5 + .5, 0., 1.) * split;
  vec3 hue = .5 + .5 * cos(6.2832 * (band * .9 + vec3(0., .33, .67)));
  c = mix(c, c * (.35 + 1.3 * hue) + hue * c.g * .35, split);

  float shards = .62 + .38 * sin(f.x * 9. + f.y * 5. + uTime * .3);
  c *= shards * 1.9;

  vec3 violet = vec3(.325, .227, .992), lav = vec3(.725, .725, .976);
  c += lav * (.0045 / (e + .0045)) * .10 * smoothstep(-.6, .4, p.x);          // lit facet edges
  c += violet * exp(-length(uv - vec2(.30, -.02)) * 2.4) * .16;               // violet haze
  c += lav * exp(-length(uv - vec2(-.5, -.42)) * 3.2) * .18;                  // glow where the beam enters

  c = 1. - exp(-c * 1.5);
  c *= 1. - .55 * dot(uv * .8, uv * .8);                                       // vignette
  vec3 b0 = vec3(.0196, .0431, .0863);
  return b0 + c * (1. - b0);
}

// liquid glass: a superellipse box that bends the light behind it inwards at the rim
float sdBox(vec2 p, vec2 b, float r){
  r = min(r, min(b.x, b.y));
  vec2 q = abs(p) - b + r;
  vec2 m = max(q, 0.);
  return pow(pow(m.x, 4.) + pow(m.y, 4.), .25) + min(max(q.x, q.y), 0.) - r;
}
float field(vec2 fc){ return min(sdBox(fc - uB0.xy, uB0.zw, uR.x), sdBox(fc - uB1.xy, uB1.zw, uR.y)); }

void main(){
  vec2 fc = gl_FragCoord.xy;
  vec3 base = bg(fc);
  float d = field(fc);
  if (d > 2.) { gl_FragColor = vec4(base, 1.); return; }

  vec2 g = vec2(field(fc + vec2(1., 0.)) - field(fc - vec2(1., 0.)), field(fc + vec2(0., 1.)) - field(fc - vec2(0., 1.)));
  g /= length(g) + 1e-5;
  bool first = sdBox(fc - uB0.xy, uB0.zw, uR.x) < sdBox(fc - uB1.xy, uB1.zw, uR.y);
  vec4 box = first ? uB0 : uB1;
  // same lens as the prism warp demo, with every size scaled to the box it sits on
  float mh = min(box.z, box.w);
  float edge = max(mh * .54, 10.);
  float depth = clamp(-d / edge, 0., 1.);
  float bend = pow(1. - depth, 2.);
  vec2 q = fc - box.xy;
  float fk = 186. / mh;                                           // wobble frequency follows the box size
  vec2 wob = vec2(sin(q.y * .019 * fk) + sin((q.x + q.y) * .011 * fk),
                  sin(q.x * .016 * fk) + sin((q.y - q.x) * .013 * fk)) * mh * .027 * smoothstep(0., .8, depth);

  vec3 col = vec3(0.);
  for (int ch = 0; ch < 3; ch++){
    float s = 1. + (float(ch) - 1.) * .06;
    vec2 pos = box.xy + q * .96 - g * bend * edge * .583 * s + wob;
    float acc = 0.;
    for (int t = 0; t < 5; t++){
      float a = 6.2832 * float(t) / 5.;
      acc += bg(pos + vec2(cos(a), sin(a)) * .75)[ch];
    }
    col[ch] = acc / 5.;
  }
  float lum = dot(col, vec3(.3, .55, .15));
  col = mix(vec3(lum), col, 1.12);
  col = col + .05 * (vec3(1.) - col) * .5 * smoothstep(.05, .5, lum);
  col *= 1. - .10 * exp(-max(-d, 0.) / (edge * .25));
  float key = pow(max(dot(g, normalize(vec2(-.55, .83))), 0.), 2.5);
  float back = pow(max(dot(g, normalize(vec2(.55, -.83))), 0.), 3.);
  float px = uRes.y / 900.;
  float inner = 1. - smoothstep(0., 2.2 * px, abs(d + 4. * px));
  col += vec3(.95, .97, 1.) * inner * (key * .55 + back * .22);
  float line = 1. - smoothstep(0., 1.2 * px, abs(d + .7 * px));
  col = mix(col, vec3(.93, .95, .98), line * (.28 + .55 * key));

  float m = clamp(.5 - d, 0., 1.);
  gl_FragColor = vec4(mix(base, col, m), 1.);
}`;

  function initGL() {
    if (!gl) return false;
    const mk = (t, src) => { const s = gl.createShader(t); gl.shaderSource(s, src); gl.compileShader(s); return gl.getShaderParameter(s, gl.COMPILE_STATUS) ? s : (console.warn(gl.getShaderInfoLog(s)), null); };
    const vs = mk(gl.VERTEX_SHADER, 'attribute vec2 a;void main(){gl_Position=vec4(a,0.,1.);}');
    const fs = mk(gl.FRAGMENT_SHADER, FRAG);
    if (!vs || !fs) return false;
    const pr = gl.createProgram(); gl.attachShader(pr, vs); gl.attachShader(pr, fs); gl.linkProgram(pr);
    if (!gl.getProgramParameter(pr, gl.LINK_STATUS)) return false;
    gl.useProgram(pr);
    const buf = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    const loc = gl.getAttribLocation(pr, 'a'); gl.enableVertexAttribArray(loc); gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
    ['uRes', 'uTime', 'uMouse', 'uScroll', 'uB0', 'uB1', 'uR'].forEach(n => (U[n] = gl.getUniformLocation(pr, n)));
    return true;
  }
  const hasGL = initGL();
  document.documentElement.classList.toggle('no-gl', !hasGL);

  function size() {
    W = innerWidth; H = innerHeight;
    // close to CSS resolution: the glass keyline needs it, the soft light does not need more
    const dpr = W < 760 ? .85 : 1;
    cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr);
    if (hasGL) gl.viewport(0, 0, cv.width, cv.height);
  }
  addEventListener('resize', size);
  addEventListener('pointermove', e => { mouse.x = e.clientX / W; mouse.y = e.clientY / H; }, { passive: true });
  size();

  const root = document.documentElement.style;
  const glassEls = [$('.nav'), $('.build pre')];
  const OFF = [-1e5, -1e5, 0, 0];
  function boxOf(el) {
    if (!el) return { v: OFF, r: 0 };
    const b = el.getBoundingClientRect(), k = cv.width / W;
    if (b.bottom < -20 || b.top > H + 20 || b.width < 2) return { v: OFF, r: 0 };
    const hw = b.width / 2 * k, hh = b.height / 2 * k;
    const rad = parseFloat(getComputedStyle(el).borderTopLeftRadius) || 0;
    return { v: [(b.left + b.width / 2) * k, (H - (b.top + b.height / 2)) * k, hw, hh], r: Math.min(rad * k, hw, hh) };
  }
  function draw(t) {
    if (!hasGL) return;
    const A = boxOf(glassEls[0]), B = boxOf(glassEls[1]);
    gl.uniform4fv(U.uB0, A.v); gl.uniform4fv(U.uB1, B.v); gl.uniform2f(U.uR, A.r, B.r);
    gl.uniform2f(U.uRes, cv.width, cv.height);
    gl.uniform1f(U.uTime, reduce ? 0 : t / 1000);
    gl.uniform2f(U.uMouse, mouse.sx, 1 - mouse.sy);
    gl.uniform1f(U.uScroll, clamp(sScroll / H, 0, 4));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }

  /* ---------- scroll-linked bits ---------- */
  const stage = $('.stage'), lines = stage ? $$('.ln', stage) : [], panel = stage && $('.panel-body', stage), beam = stage && $('.beam', stage);
  const rules = $$('.rule');

  function linked() {
    if (stage) {
      const r = stage.getBoundingClientRect();
      const span = r.height - innerHeight;
      const p = clamp(-r.top / span, 0, 1);
      const k = clamp((p - .06) / .82, 0, 1) * lines.length;
      lines.forEach((l, i) => l.classList.toggle('on', i < k - .15));
      const ph = panel.clientHeight;
      beam.style.setProperty('--by', (clamp((p - .06) / .82, 0, 1) * (ph - 2)).toFixed(1) + 'px');
      beam.style.setProperty('--bo', (p > .04 && p < .96 ? 1 : 0));
    }
    rules.forEach(el => {
      const r = el.getBoundingClientRect();
      el.style.setProperty('--p', reduce ? 1 : clamp((innerHeight * .95 - r.top) / (innerHeight * .5), 0, 1).toFixed(3));
    });
  }

  let last = 0;
  function loop(t) {
    const dt = Math.min(Math.max((t - last) / 1000, 0.001), 0.05);
    last = t;
    stepScroll(dt);
    const km = reduce ? 1 : 1 - Math.exp(-dt / .25);
    const ks = reduce ? 1 : 1 - Math.exp(-dt / .18);
    mouse.sx += (mouse.x - mouse.sx) * km;
    mouse.sy += (mouse.y - mouse.sy) * km;
    sScroll += (scrollY - sScroll) * ks;
    draw(t);
    linked();
    // chromatic split on the big type follows the damped pointer
    const dx = (mouse.sx - .5) * 2, dy = (mouse.sy - .5) * 2;
    root.setProperty('--cx', (dx * 7 + 3).toFixed(2) + 'px');
    root.setProperty('--cy', (dy * 4).toFixed(2) + 'px');
    cv.style.opacity = clamp(1 - sScroll / H * .34, .5, 1).toFixed(3);
    requestAnimationFrame(loop);
  }
  requestAnimationFrame(loop);

  /* ---------- reveals ---------- */
  const io = new IntersectionObserver(es => es.forEach(e => {
    if (e.isIntersecting) { e.target.classList.add('in'); io.unobserve(e.target); }
  }), { threshold: .4 });
  $$('.sweep').forEach(el => io.observe(el));

  // hero headline: lines rise out of a mask, once
  if (!reduce && 'animate' in Element.prototype) {
    $$('h1 .line > span').forEach((el, i) => el.animate(
      [{ transform: 'translateY(105%)' }, { transform: 'none' }],
      { duration: 1100, delay: 150 + i * 140, easing: 'cubic-bezier(.2,.7,.2,1)', fill: 'backwards' }
    ));
  }
})();
