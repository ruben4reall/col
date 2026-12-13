/* Col website. The page opens on a Mac that works: js/try/ draws it and runs it. This file is the page around it: the
   list on the right, which the scroll moves from one feature to the next, the downloads and the sounds. */
import { sound } from './sound.js';
import { createMac } from './try/mac.js';

const $ = (selector, root = document) => root.querySelector(selector);
const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];

// The speaker in the bar.
{
  const toggle = $('.bar-sound');
  toggle.setAttribute('aria-pressed', String(sound.enabled));
  toggle.addEventListener('click', () => {
    sound.enabled = !sound.enabled;
    toggle.setAttribute('aria-pressed', String(sound.enabled));
    if (sound.enabled) sound.play('on');
  });
}

/* Visitors on Windows or Linux get their own edition first, the Mac one click away. Without JavaScript every download
   is the Mac's, and the Windows and Linux section offers the others. */
(() => {
  const mac = 'https://github.com/ruben4reall/col/releases/latest/download/Col.dmg';
  const win = 'https://github.com/ruben4reall/col/releases/latest/download/Col-windows-setup.exe';
  const platform = navigator.userAgentData?.platform || navigator.platform || '';
  const android = /android/i.test(navigator.userAgent);
  const os = /^win/i.test(platform) ? 'Windows' : /linux/i.test(platform) && !android ? 'Linux' : null;
  if (!os) return;
  for (const link of $$('[data-download]')) {
    link.href = os === 'Windows' ? win : '#everywhere';
    if (!link.hasAttribute('data-short')) link.textContent = os === 'Windows' ? 'Download for Windows' : 'Get Col for Linux';
  }
  const others = os === 'Windows' ? [['Mac', mac], ['Linux', '#everywhere']] : [['Mac', mac], ['Windows', win]];
  for (const line of $$('[data-download-also]')) {
    const link = ([name, href]) => Object.assign(document.createElement('a'), { href, textContent: name });
    line.replaceChildren(`Col for ${os} is a preview. Also for `, link(others[0]), ' and ', link(others[1]), '.');
  }
})();

// The visit: the scroll says which feature is on the Mac.
{
  const tour = $('.tour');
  const guide = $('.guide');
  const run = $('.guide-run');
  const intro = $('.intro-in');
  const feats = $$('.feat');
  const steps = feats.map((feat) => feat.dataset.step);
  const said = $('#said');
  const WELCOME = 0.6;   // how long the welcome lasts, in stretches of scroll
  let at = -1;
  let timer = 0;
  let sized = '';

  // A finger taps where a mouse clicks.
  const finger = matchMedia('(hover: none) and (pointer: coarse)').matches;
  const worded = (text) => (finger ? text.replace(/\bClick\b/g, 'Tap').replace(/\bclick\b/g, 'tap') : text);
  if (finger) {
    for (const node of $$('.intro p, .try')) {
      const walk = document.createTreeWalker(node, NodeFilter.SHOW_TEXT);
      while (walk.nextNode()) walk.currentNode.data = worded(walk.currentNode.data);
    }
  }

  // Each feature's invitation gives way to what happened, and comes back with the feature.
  const tries = feats.map((feat) => $('.try', feat));
  const invitations = tries.map((node) => [...node.childNodes]);
  const tell = (message) => {
    if (at < 1) return;
    const text = worded(message);
    const node = tries[at - 1];
    node.textContent = text;
    node.getAnimations?.().forEach((animation) => animation.cancel());
    node.animate?.([{ opacity: 0.2 }, { opacity: 1 }], 260);
    said.textContent = text;
    place();
  };
  const tried = (step) => {
    const index = steps.indexOf(step);
    if (index >= 0) feats[index].classList.add('done');
  };

  const mac = createMac($('#screen'), { tell, tried });

  const stretch = () => (tour.offsetHeight - innerHeight) / (WELCOME + feats.length);

  // Where the list rests: the feature of the moment in view, with the names around it.
  function place() {
    const view = guide.clientHeight;
    const headings = feats.map((feat) => feat.firstElementChild.offsetHeight);
    const open = at === 0 ? intro.offsetHeight : 0;
    const more = at > 0 ? $('.more > div', feats[at - 1]).scrollHeight : 0;
    const padding = parseFloat(getComputedStyle(run).paddingTop);
    const total = padding + open + headings.reduce((a, b) => a + b, 0) + more + 60;
    const before = padding + headings.slice(0, Math.max(0, at - 1)).reduce((a, b) => a + b, 0);
    const block = at > 0 ? headings[at - 1] + more : open;
    let shift = 0;
    if (at > 0 && total > view) {
      const room = Math.max(view * 0.06, Math.min(view * 0.32, view - block - 70));
      shift = Math.max(view - total, Math.min(0, room - before));
    }
    run.style.setProperty('--shift', `${shift}px`);
  }

  function show(index, { now = false } = {}) {
    if (index === at) return;
    if (at > 0) tries[at - 1].replaceChildren(...invitations[at - 1]);
    at = index;
    tour.dataset.at = at;
    feats.forEach((feat, i) => {
      feat.classList.toggle('now', i === at - 1);
      feat.firstElementChild.firstElementChild.setAttribute('aria-current', i === at - 1 ? 'step' : 'false');
    });
    place();
    // A quick scroll past a feature does not start it.
    clearTimeout(timer);
    timer = setTimeout(() => mac.scene(at ? steps[at - 1] : 'welcome'), now ? 0 : 130);
  }

  function read() {
    const top = tour.getBoundingClientRect().top;
    const y = -top / stretch();
    show(y < WELCOME ? 0 : Math.min(feats.length, 1 + Math.floor(y - WELCOME)));
    document.documentElement.classList.toggle('past', top + tour.offsetHeight < 70);
    mac.visible(top + tour.offsetHeight > 0);
  }

  function go(index) {
    const y = tour.offsetTop + stretch() * (index ? WELCOME + index - 0.6 : 0);
    scrollTo({ top: y, behavior: 'instant' });
    if (index === at) mac.scene(index ? steps[index - 1] : 'welcome');
  }

  feats.forEach((feat, i) => feat.firstElementChild.firstElementChild.addEventListener('click', () => {
    sound.play('tick');
    const again = i + 1 === at;
    if (again) tries[i].replaceChildren(...invitations[i]);
    go(i + 1);
    history.replaceState(null, '', `#${steps[i]}`);
  }));

  // The questions offered beside the AI page.
  for (const button of $$('[data-ask]')) button.addEventListener('click', () => mac.ask(button.dataset.ask));
  // The lid beside the folding desktop.
  const lid = $('[data-lid]');
  const angle = $('.lid output');
  lid.addEventListener('input', () => mac.lid(Number(lid.value)));
  lid.addEventListener('change', () => mac.lidDone());
  mac.onLid = (value) => { lid.value = value; angle.textContent = `${Math.round(value)}°`; };

  let waiting = false;
  addEventListener('scroll', () => {
    if (waiting) return;
    waiting = true;
    requestAnimationFrame(() => { waiting = false; read(); });
  }, { passive: true });
  const resize = () => {
    // A phone's address bar comes and goes: only a real change of shape counts.
    const size = `${innerWidth}x${Math.round(innerHeight / 120)}`;
    if (size !== sized) { sized = size; mac.measure(); }
    place();
    read();
  };
  addEventListener('resize', resize);
  document.fonts?.ready.then(() => place());
  resize();
  const asked = steps.indexOf(location.hash.slice(1));
  if (asked >= 0) go(asked + 1);
}

// Ruben's own page counter (ruben-analytics): one anonymous page view, no cookie, no identifier, sent only from the
// published site.
addEventListener('load', () => {
  if (!/^get(col|islet)\.vercel\.app$/.test(location.hostname)) return;
  const endpoint = 'https://ruben-analytics.vercel.app/api/hit';
  const body = JSON.stringify({ site: 'islet', path: location.pathname, ref: document.referrer });
  try { if (!navigator.sendBeacon(endpoint, body)) throw new Error('beacon'); }
  catch { fetch(endpoint, { method: 'POST', body, keepalive: true }).catch(() => {}); }
});
