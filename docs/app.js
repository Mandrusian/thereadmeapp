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

void main(){
  vec2 uv = (gl_FragCoord.xy - .5 * uRes) / uRes.y;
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
  vec3 bg = vec3(.0196, .0431, .0863);
  gl_FragColor = vec4(bg + c * (1. - bg), 1.);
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
    ['uRes', 'uTime', 'uMouse', 'uScroll'].forEach(n => (U[n] = gl.getUniformLocation(pr, n)));
    return true;
  }
  const hasGL = initGL();
  document.documentElement.classList.toggle('no-gl', !hasGL);

  function size() {
    W = innerWidth; H = innerHeight;
    // the art is soft light, so it renders at a fraction of the screen resolution to keep scrolling smooth
    const dpr = W < 760 ? .8 : .7;
    cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr);
    if (hasGL) gl.viewport(0, 0, cv.width, cv.height);
  }
  addEventListener('resize', size);
  addEventListener('pointermove', e => { mouse.x = e.clientX / W; mouse.y = e.clientY / H; }, { passive: true });
  size();

  const root = document.documentElement.style;
  function draw(t) {
    if (!hasGL) return;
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

  /* ---------- demo: the app window ---------- */
  const SAMPLE = [
    '# Readme',
    'A small app for **markdown** files, with _inline_ `code` and [links](https://github.com/Mandrusian/thereadmeapp).',
    '## Tasks',
    '- [x] Tick tasks with a click',
    '- [ ] Edit in place',
    '- Plain bullets work too',
    '> Markers hide until you are on the line.',
    '## Code',
    '```swift',
    'let name = "Readme"',
    '// prints a greeting',
    'print("Hello, \\(name)! You have 3 files.")',
    '```'
  ];
  let docLines = SAMPLE.slice(), mode = 'read', active = -1;
  const win = $('#appwin'), docEl = $('#demo-doc'), srcEl = $('#demo-src'), status = $('#demo-hint'), pane = $('#pane');
  const insp = $('#insp'), olBtn = $('#ol'), aaBtn = $('#aa');
  const FAMILIES = ['sans', 'serif', 'mono'];
  
  const esc = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  const inline = s => esc(s)
    .replace(/`([^`]+)`/g, '<code>$1</code>')
    .replace(/\*\*([^*]+)\*\*/g, '<b>$1</b>')
    .replace(/(^|[^\w])_([^_]+)_/g, '$1<em>$2</em>')
    .replace(/~~([^~]+)~~/g, '<s>$1</s>')
    .replace(/\[([^\]]+)\]\((https?:[^)\s]+)\)/g, '<a href="$2" tabindex="-1">$1</a>');

  const TOKEN = /(\/\/.*$)|("(?:[^"\\]|\\.)*")|\b(let|var|func|struct|class|return|if|else|for|in|import)\b|\b(\d+)\b/g;
  function highlight(line) {
    let out = '', last = 0, m;
    TOKEN.lastIndex = 0;
    while ((m = TOKEN.exec(line))) {
      out += esc(line.slice(last, m.index));
      const cls = m[1] ? 'cm' : m[2] ? 'st' : m[3] ? 'kw' : 'nm';
      out += `<span class="${cls}">${esc(m[0])}</span>`;
      last = m.index + m[0].length;
    }
    return out + esc(line.slice(last));
  }

  // one pass over the lines: what kind of row each one is
  function classify() {
    let inFence = false, lang = '';
    return docLines.map((line, i) => {
      const f = line.match(/^```(\w*)/);
      if (f) {
        const role = inFence ? 'bot' : 'top';
        inFence = !inFence;
        lang = inFence ? f[1] : '';
        return { i, kind: 'fence', role, lang: '' };
      }
      if (inFence) return { i, kind: 'code', role: '', lang };
      return { i, kind: 'text', role: '', lang: '' };
    });
  }

  function codeWrap(start) {
    const w = document.createElement('div');
    w.className = 'cblk';
    const b = document.createElement('button');
    b.className = 'cp'; b.type = 'button'; b.textContent = 'Copy';
    b.addEventListener('click', async e => {
      e.stopPropagation();
      const out = [];
      for (let k = start + 1; k < docLines.length && !/^```/.test(docLines[k]); k++) out.push(docLines[k]);
      try { await navigator.clipboard.writeText(out.join('\n')); } catch (_) { /* clipboard may be blocked */ }
      b.textContent = 'Copied'; setTimeout(() => (b.textContent = 'Copy'), 1200);
    });
    w.appendChild(b);
    return w;
  }

  function textRow(line, i) {
    let m;
    if ((m = line.match(/^(#{1,4}) (.*)$/))) { const n = m[1].length; return { cls: 'h' + n, html: `<h${n}>${inline(m[2])}</h${n}>` }; }
    if ((m = line.match(/^- \[( |x)\] (.*)$/))) return { cls: 'task', html: `<p><button class="tk${m[1] === 'x' ? ' on' : ''}" data-i="${i}" role="checkbox" aria-checked="${m[1] === 'x'}" aria-label="${esc(m[2])}"></button>${inline(m[2])}</p>` };
    if ((m = line.match(/^- (.*)$/))) return { cls: 'li', html: `<p>${inline(m[1])}</p>` };
    if ((m = line.match(/^> ?(.*)$/))) return { cls: 'bq', html: `<blockquote>${inline(m[1])}</blockquote>` };
    return { cls: '', html: `<p>${inline(line) || '&nbsp;'}</p>` };
  }

  function paint(focusAt) {
    docEl.textContent = '';
    let wrap = null;
    classify().forEach(({ i, kind, role, lang }) => {
      const line = docLines[i];
      const row = document.createElement('div');
      const editing = mode === 'edit' && i === active;
      if (kind === 'fence' && role === 'top') { wrap = codeWrap(i); docEl.appendChild(wrap); }
      const host = wrap || docEl;
      if (kind === 'fence' && role === 'bot') wrap = null;
      let cls = 'row', html = '';
      if (kind === 'text') { const r = textRow(line, i); cls += ' ' + r.cls; html = r.html; }
      else { cls += ' cb' + (kind === 'fence' ? ' fence ' + role : ''); html = kind === 'code' ? (lang ? highlight(line) : esc(line)) : ''; }
      row.className = cls + (editing ? ' editing' : '') + (mode === 'edit' ? ' edit-ok' : '');
      if (editing) {
        const inp = document.createElement('textarea'); inp.rows = 1; inp.spellcheck = false;
        const lvl = (line.match(/^(#{1,4}) /) || [])[1];
        if (lvl) inp.className = 'h' + lvl.length;
        if (kind !== 'text') inp.className = 'mono';
        inp.value = line; inp.setAttribute('aria-label', 'Edit line ' + (i + 1));
        const fit = () => { inp.style.height = '0'; inp.style.height = inp.scrollHeight + 'px'; };
        inp.addEventListener('input', () => { docLines[i] = inp.value.replace(/\n/g, ' '); fit(); stats(); });
        inp.addEventListener('keydown', e => {
          if (e.key === 'Escape') { active = -1; paint(); }
          else if (e.key === 'Enter') { e.preventDefault(); docLines.splice(i + 1, 0, ''); active = i + 1; paint(true); }
          else if (e.key === 'Backspace' && inp.value === '' && docLines.length > 1) { e.preventDefault(); docLines.splice(i, 1); active = Math.max(0, i - 1); paint(true); }
          else if (e.key === 'ArrowUp' && i > 0) { e.preventDefault(); active = i - 1; paint(true); }
          else if (e.key === 'ArrowDown' && i < docLines.length - 1) { e.preventDefault(); active = i + 1; paint(true); }
        });
        row.appendChild(inp);
        host.appendChild(row);
        fit();
        if (focusAt) { inp.focus(); inp.setSelectionRange(inp.value.length, inp.value.length); }
        return;
      }
      row.innerHTML = html;
      if (mode === 'edit') {
        row.tabIndex = 0;
        row.addEventListener('click', e => { if (e.target.closest('.tk')) return; active = i; paint(true); });
        row.addEventListener('keydown', e => { if (e.key === 'Enter') { active = i; paint(true); } });
      }
      host.appendChild(row);
    });
    $$('.tk', docEl).forEach(b => b.addEventListener('click', () => {
      const i = +b.dataset.i;
      docLines[i] = docLines[i].replace(/^- \[( |x)\]/, (_, v) => `- [${v === 'x' ? ' ' : 'x'}]`);
      paint();
      const nb = $(`.tk[data-i="${i}"]`, docEl); if (nb) nb.focus();
    }));
    stats(); outline();
  }

  function stats() {
    const words = docLines.join(' ').replace(/[#>*_`~\[\]()-]/g, ' ').split(/\s+/).filter(Boolean).length;
    status.textContent = `${words} words    ${Math.max(1, Math.ceil(words / 200))} min read`;
  }

  function outline() {
    if (insp.hidden) return;
    insp.textContent = '';
    docLines.forEach((line, i) => {
      const m = line.match(/^(#{1,4}) (.*)$/);
      if (!m) return;
      const b = document.createElement('button');
      b.className = 'l' + m[1].length; b.textContent = m[2];
      b.addEventListener('click', () => {
        const target = $$('.row', docEl)[i];
        if (target) pane.scrollTo({ top: target.offsetTop - 40, behavior: reduce ? 'auto' : 'smooth' });
      });
      insp.appendChild(b);
    });
  }

  function setMode(m) {
    if (mode === 'source') docLines = srcEl.value.split('\n');
    mode = m; active = -1; win.dataset.mode = m;
    $$('.seg button', win).forEach(b => b.setAttribute('aria-selected', String(b.dataset.mode === m)));
    const src = m === 'source';
    srcEl.hidden = !src; docEl.hidden = src;
    if (src) { srcEl.value = docLines.join('\n'); srcEl.style.height = Math.max(pane.clientHeight - 120, srcEl.scrollHeight) + 'px'; stats(); } else paint();
  }
  $$('.seg button', win).forEach(b => b.addEventListener('click', () => setMode(b.dataset.mode)));
  srcEl.addEventListener('input', () => { docLines = srcEl.value.split('\n'); stats(); });
  const aaMenu = $('#aa-menu');
  const closeMenu = () => { aaMenu.hidden = true; aaBtn.setAttribute('aria-expanded', 'false'); };
  aaBtn.addEventListener('click', e => { e.stopPropagation(); aaMenu.hidden = !aaMenu.hidden; aaBtn.setAttribute('aria-expanded', String(!aaMenu.hidden)); });
  $$('button', aaMenu).forEach(b => b.addEventListener('click', () => {
    FAMILIES.forEach(f => win.classList.remove(f));
    win.classList.add(b.dataset.fam);
    $$('button', aaMenu).forEach(x => x.setAttribute('aria-checked', String(x === b)));
    closeMenu();
  }));
  document.addEventListener('click', closeMenu);
  document.addEventListener('keydown', e => { if (e.key === 'Escape') closeMenu(); });
  olBtn.addEventListener('click', () => {
    insp.hidden = !insp.hidden;
    olBtn.setAttribute('aria-pressed', String(!insp.hidden));
    outline();
  });
  paint();

  /* ---------- code block buttons ---------- */
  const note = $('#code-note'), confirmBox = $('#confirm');
  $('#copy-btn').addEventListener('click', async e => {
    const btn = e.currentTarget;
    const text = $('#codebox pre').innerText;
    try { await navigator.clipboard.writeText(text); } catch (_) { /* clipboard may be blocked */ }
    btn.textContent = 'Copied'; setTimeout(() => (btn.textContent = 'Copy'), 1200);
  });
  $('#run-btn').addEventListener('click', () => { confirmBox.hidden = false; note.textContent = ''; $('#c-cancel').focus(); });
  $('#c-cancel').addEventListener('click', () => { confirmBox.hidden = true; $('#run-btn').focus(); });
  $('#c-run').addEventListener('click', () => {
    confirmBox.hidden = true;
    note.textContent = 'In the app this opens Terminal. Nothing runs on this page.';
  });
})();
