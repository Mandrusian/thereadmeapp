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

// liquid glass lens, the same code as the prism warp lab, run once per box.
// Only the warp size changes: edge, refraction and wobble scale with the box (lab lens: 120, 70 and 6 px at a 222 px half size).
vec3 tex(vec2 p){ return bg(p); }
float sdBox(vec2 p, vec2 hb, float rad){
  bool circ = rad < 0.;   // negative radius: plain circular corners
  rad = abs(rad);
  float r = min(rad, min(hb.x, hb.y));
  vec2 q = abs(p) - hb + r;
  vec2 m = max(q, 0.);
  float n = (circ || r >= min(hb.x, hb.y) - .5) ? length(m) : pow(pow(m.x, 4.) + pow(m.y, 4.), .25);   // full-height radius = a true pill
  return n + min(max(q.x, q.y), 0.) - r;
}
vec3 lens(vec2 fc, vec4 G, float rad, vec3 base, out float m){
  vec2 q = fc - G.xy;
  float d = sdBox(q, G.zw, rad);
  m = clamp(.5 - d, 0., 1.);
  if (d > 2.) return base;
  float edgeW = min(120., min(G.z, G.w) * .95);
  float sc = edgeW / 120.;
  float refr = 70. * sc, wobPx = 6. * sc, blur = .6;
  vec2 g = vec2(sdBox(q + vec2(1., 0.), G.zw, rad) - sdBox(q - vec2(1., 0.), G.zw, rad),
                sdBox(q + vec2(0., 1.), G.zw, rad) - sdBox(q - vec2(0., 1.), G.zw, rad));
  g /= length(g) + 1e-5;
  float depth = clamp(-d / edgeW, 0., 1.);
  float bend = pow(1. - depth, 2.);
  vec2 wob = vec2(sin(fc.y * .019 / sc) + sin((fc.x + fc.y) * .011 / sc),
                  sin(fc.x * .016 / sc) + sin((fc.y - fc.x) * .013 / sc)) * wobPx * smoothstep(0., .8, depth);
  vec3 col = vec3(0.);
  for (int ch = 0; ch < 3; ch++){
    float s = 1. + (float(ch) - 1.) * .06;
    vec2 pos = G.xy + q * .96 - g * bend * refr * s + wob;
    float acc = 0.;
    for (int t = 0; t < 5; t++){
      float a = 6.2832 * float(t) / 5.;
      acc += tex(pos + vec2(cos(a), sin(a)) * blur)[ch];
    }
    col[ch] = acc / 5.;
  }
  float lum = dot(col, vec3(.3, .55, .15));
  col = mix(vec3(lum), col, 1.12);
  col = col + .05 * (vec3(1.) - col) * .5 * smoothstep(.05, .5, lum);
  col *= 1. - .10 * exp(-max(-d, 0.) / (edgeW * .25));
  float key = pow(max(dot(g, normalize(vec2(-.55, .83))), 0.), 2.5);
  float back = pow(max(dot(g, normalize(vec2(.55, -.83))), 0.), 3.);
  float inner = 1. - smoothstep(0., 2.2, abs(d + 4.));
  float line = 1. - smoothstep(0., 1.2, abs(d + .7));
  col = mix(col, vec3(.93, .95, .98), line * (.06 + .3 * key));
  return col;
}

`;
  const MAIN1 = `
void main(){
  vec2 fc = gl_FragCoord.xy;
  vec3 base = bg(fc), c = base;
  float m0, m1;
  c = mix(c, lens(fc, uB0, uR.x, base, m0), m0);
  c = mix(c, lens(fc, uB1, uR.y, base, m1), m1);
  gl_FragColor = vec4(c, 1.);
}`;
  // the code box has its own canvas inside the page flow, so its edge scrolls with the text
  const MAIN2 = `
uniform vec2 uOrg; uniform float uFade;
void main(){
  vec2 fc = gl_FragCoord.xy + uOrg;
  float m;
  vec3 c = lens(fc, uB1, uR.y, bg(fc), m);
  c = mix(vec3(.0196, .0431, .0863), c, uFade);
  gl_FragColor = vec4(c * m, m);
}`;

  function initGL() {
    if (!gl) return false;
    const mk = (t, src) => { const s = gl.createShader(t); gl.shaderSource(s, src); gl.compileShader(s); return gl.getShaderParameter(s, gl.COMPILE_STATUS) ? s : (console.warn(gl.getShaderInfoLog(s)), null); };
    const vs = mk(gl.VERTEX_SHADER, 'attribute vec2 a;void main(){gl_Position=vec4(a,0.,1.);}');
    const fs = mk(gl.FRAGMENT_SHADER, FRAG + MAIN1);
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
  // every glass box except the fixed nav gets its own canvas inside the page flow, so its edge scrolls with the text
  const boxes = [];
  function makeBox(el, host, wrapIt) {
    const c = document.createElement('canvas'); c.className = 'glass-cv'; c.setAttribute('aria-hidden', 'true');
    const g = c.getContext('webgl', { antialias: false, alpha: true, premultipliedAlpha: true });
    if (!g) return;
    const sh = (t, src) => { const s = g.createShader(t); g.shaderSource(s, src); g.compileShader(s); return g.getShaderParameter(s, g.COMPILE_STATUS) ? s : (console.warn(g.getShaderInfoLog(s)), null); };
    const v = sh(g.VERTEX_SHADER, 'attribute vec2 a;void main(){gl_Position=vec4(a,0.,1.);}'), f = sh(g.FRAGMENT_SHADER, FRAG + MAIN2);
    if (!v || !f) return;
    const p = g.createProgram(); g.attachShader(p, v); g.attachShader(p, f); g.linkProgram(p);
    if (!g.getProgramParameter(p, g.LINK_STATUS)) return;
    g.useProgram(p);
    g.bindBuffer(g.ARRAY_BUFFER, g.createBuffer());
    g.bufferData(g.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), g.STATIC_DRAW);
    const l = g.getAttribLocation(p, 'a'); g.enableVertexAttribArray(l); g.vertexAttribPointer(l, 2, g.FLOAT, false, 0, 0);
    const u = {}; ['uRes', 'uTime', 'uMouse', 'uScroll', 'uB1', 'uR', 'uOrg', 'uFade'].forEach(n => (u[n] = g.getUniformLocation(p, n)));
    let rectEl = el;
    if (wrapIt) {
      rectEl = el.parentNode;
      rectEl.insertBefore(c, el);
    } else el.insertBefore(c, el.firstChild);
    boxes.push({ el, rectEl, c, g, u });
  }
  if (hasGL) {
    const pre = $('.build pre'); if (pre) makeBox(pre, null, true);
    $$('.btn, .nav nav .pill').forEach(el => makeBox(el, null, false));
  }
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
  const glassEls = [$('.nav')];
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
    const A = boxOf(glassEls[0]), B = { v: OFF, r: 0 };
    gl.uniform4fv(U.uB0, A.v); gl.uniform4fv(U.uB1, B.v); gl.uniform2f(U.uR, A.r, B.r);
    gl.uniform2f(U.uRes, cv.width, cv.height);
    gl.uniform1f(U.uTime, reduce ? 0 : t / 1000);
    gl.uniform2f(U.uMouse, mouse.sx, 1 - mouse.sy);
    gl.uniform1f(U.uScroll, clamp(sScroll / H, 0, 4));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    drawBox(t);
  }
  function drawBox(t) {
    const k = cv.width / W;
    for (const o of boxes) {
      const r = o.rectEl.getBoundingClientRect();
      if (r.bottom < -20 || r.top > H + 20 || r.width < 2) continue;
      const w = Math.max(1, Math.round(r.width * k)), h = Math.max(1, Math.round(r.height * k)), g = o.g, u = o.u;
      if (o.c.width !== w || o.c.height !== h) { o.c.width = w; o.c.height = h; g.viewport(0, 0, w, h); }
      const rad = parseFloat(getComputedStyle(o.el).borderTopLeftRadius) || 0;
      g.uniform2f(u.uRes, cv.width, cv.height);
      g.uniform1f(u.uTime, reduce ? 0 : t / 1000);
      g.uniform2f(u.uMouse, mouse.sx, 1 - mouse.sy);
      g.uniform1f(u.uScroll, clamp(sScroll / H, 0, 4));
      g.uniform4f(u.uB1, (r.left + r.width / 2) * k, (H - (r.top + r.height / 2)) * k, w / 2, h / 2);
      g.uniform2f(u.uR, 0, -Math.min(rad * k, w / 2, h / 2));
      g.uniform2f(u.uOrg, r.left * k, (H - r.bottom) * k);
      g.uniform1f(u.uFade, parseFloat(cv.style.opacity) || 1);
      g.drawArrays(g.TRIANGLES, 0, 3);
    }
  }

  const copyBtn = $('.copy');
  if (copyBtn) copyBtn.addEventListener('click', async () => {
    const text = $('.build pre').textContent.trim();
    try { await navigator.clipboard.writeText(text); } catch {
      const ta = document.createElement('textarea'); ta.value = text; document.body.appendChild(ta); ta.select(); document.execCommand('copy'); ta.remove();
    }
    copyBtn.classList.add('done'); copyBtn.setAttribute('aria-label', 'Copied');
    setTimeout(() => { copyBtn.classList.remove('done'); copyBtn.setAttribute('aria-label', 'Copy command'); }, 1600);
  });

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
