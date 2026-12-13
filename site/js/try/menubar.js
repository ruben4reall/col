/* The menu bar: the menus, the time, and what Col makes of the rest. One icon for the battery, Wi-Fi and volume, and
   drawers for the icons of other apps. */
import { glyph } from '../glyphs.js';

const APPS = [
  ['Files & Cloud', 'cloud', [['Cloud Drive', 'cloud', '#5b93f5'], ['Photo Sync', 'photo', '#f0a04b']]],
  ['Security & VPN', 'lock', [['Private VPN', 'shield', '#5fb878'], ['Passwords', 'key', '#8a8a94']]],
  ['Messages', 'chat', [['Team Chat', 'chat', '#8f6ae8'], ['Mail Bridge', 'mail', '#5aa7e0']]],
  ['AI', 'sparkles', [['Assistant', 'sparkles', '#d56fb4'], ['Dictation', 'wave', '#e0605f']]],
  ['Developer', 'hammer', [['Containers', 'box', '#5fa3ad'], ['Dev Server', 'terminal', '#55555c']]],
  ['Other', 'box', [['Mini Player', 'music', '#e8566f'], ['System Stats', 'chip', '#6f6ae6']]],
];
const polar = (angle, r = 9.1) => { const a = (angle * Math.PI) / 180; return `${(11 + r * Math.cos(a)).toFixed(2)} ${(11.4 - r * Math.sin(a)).toFixed(2)}`; };
const arc = (from, to) => `M${polar(from)}A9.1 9.1 0 0 1 ${polar(to)}`;

export function createMenuBar(col) {
  const { h, tell, tried, sound } = col;
  const node = h(`<div class="mb"><div class="mb-left"><b>Finder</b><span>File</span><span>Edit</span><span>View</span><span>Go</span><span class="wide">Window</span><span class="wide">Help</span></div>
    <div class="mb-right">
      <div class="mb-extra" aria-hidden="true">${APPS.flatMap(([, , apps]) => apps).map(([, icon]) => `<span>${glyph(icon, 15)}</span>`).join('')}</div>
      <button type="button" class="mb-drawer" aria-label="All icons" hidden>${glyph('drawers', 16)}</button>
      <button type="button" class="mb-one" aria-label="Battery, Wi-Fi and volume" hidden><span class="ring"></span><span class="parts"></span></button>
      <span class="mb-std">${glyph('wifi', 15)}<span class="pill"><i></i></span></span>
      <time class="mb-time"></time>
    </div></div>`);
  const $ = (selector) => node.querySelector(selector);
  const one = $('.mb-one'), drawer = $('.mb-drawer'), extra = $('.mb-extra');
  const BATTERY = 82;
  let panel = null;
  let wifi = true;

  const volume = () => (col.level.muted ? 0 : col.level.volume);
  const speaker = () => (volume() === 0 ? 'speaker.mute' : volume() < 0.5 ? 'speaker.low' : 'speaker');
  function ring() {
    const dots = Math.ceil(volume() * 4 - 0.001);
    const full = (BATTERY / 100) * 150;
    const left = Math.min(75, full), right = Math.max(0, full - 75);
    return `<svg viewBox="0 0 22 22" width="22" height="22" aria-hidden="true"><g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path opacity="0.35" d="${arc(204, 129)}"/><path opacity="0.35" d="${arc(51, -24)}"/><path d="${arc(204, 204 - left)}"/>${right ? `<path d="${arc(51, 51 - right)}"/>` : ''}</g>
      <text x="11" y="5.6" text-anchor="middle" font-size="6.4" font-weight="800" fill="currentColor">${BATTERY}</text>
      <g transform="translate(6.1 6.5) scale(0.61)" opacity="${wifi ? 1 : 0.35}"><path fill="currentColor" d="M8 11.2A1.7 1.7 0 0 1 9.5 12.2L8 14L6.5 12.2A1.7 1.7 0 0 1 8 11.2Z"/><path fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" d="M1.6 6.2A9.2 9.2 0 0 1 14.4 6.2M3.8 9A6 6 0 0 1 12.2 9"/></g>
      <g fill="currentColor">${[218, 251, 289, 322].map((angle, i) => { const [x, y] = polar(angle, 9.1).split(' '); return `<circle cx="${x}" cy="${y}" r="1.25" opacity="${i < dots ? 1 : 0.35}"/>`; }).join('')}</g></svg>`;
  }

  function refresh() {
    one.querySelector('.ring').innerHTML = ring();
    one.querySelector('.parts').innerHTML = `<span>${glyph('network', 14)}340 KB/s</span><span>${glyph(speaker(), 16)}</span><span>${glyph('wifi', 15)}</span><span class="pill big"><i style="width:${BATTERY}%"></i><b>${BATTERY}</b></span>`;
    panel?.refresh?.();
  }

  function close() {
    if (!panel) return;
    const { box, from } = panel;
    panel = null;
    from.classList.remove('on');
    box.classList.remove('in');
    setTimeout(() => box.remove(), 200);
  }
  function show(from, box, refreshPanel) {
    close();
    col.mac.append(box);
    const at = col.spot(from);
    const width = box.offsetWidth;
    const left = Math.max(8, Math.min(col.W - width - 8, at.x - width * (from === drawer ? 0.5 : 0.8)));
    box.style.left = `${left}px`;
    box.style.setProperty('--stem', `${at.x - left}px`);
    box.style.transformOrigin = `${at.x - left}px 0`;
    void box.offsetWidth;
    box.classList.add('in');
    from.classList.add('on');
    panel = { box, from, refresh: refreshPanel };
    sound.play('open');
  }

  // MARK: One icon

  const line = (id, icon, colour, name, value, open) => `<button type="button" class="line" data-line="${id}" ${open ? '' : 'disabled'}><i style="--c:${colour}">${glyph(icon, 15)}</i><span>${name}</span><em>${value}</em>${open ? glyph('chevron', 11) : '<s></s>'}</button>`;
  function openPanel() {
    const box = h('<div class="panel one-panel" role="dialog" aria-label="Battery, Wi-Fi and volume"><div></div></div>');
    const body = box.firstElementChild;
    let at = 'list';
    const slider = () => `<input type="range" min="0" max="100" value="${Math.round(volume() * 100)}" aria-label="Volume" style="--v:${volume() * 100}%">`;
    const head = (name, value) => `<header><button type="button" data-back aria-label="Back">${glyph('back', 13)}</button><b>${name}</b><em>${value}</em></header>`;
    const views = {
      list: () => `${line('battery', 'battery', '#30c552', 'Battery', `${BATTERY}%`, true)}${line('wifi', 'wifi', '#1f9bff', 'Wi-Fi', wifi ? 'Atelier' : 'Off', true)}${line('bluetooth', 'bluetooth', '#7b7cf5', 'Bluetooth', '2 devices')}
        <div class="line slide"><i style="--c:#ff3b6b">${glyph(speaker(), 15)}</i>${slider()}<em>${Math.round(volume() * 100)}%</em><button type="button" data-line="volume" aria-label="Volume">${glyph('chevron', 11)}</button></div>
        ${line('network', 'network', '#1fc8d8', 'Network activity', '340 KB/s')}${line('memory', 'memory', '#d84ff0', 'Memory', '48%')}${line('cpu', 'chip', '#ff8f2b', 'Processor', '23%')}${line('disk', 'disk', '#8e8e93', 'Disk', '389 GB')}`,
      volume: () => `${head('Volume', `${Math.round(volume() * 100)}%`)}<div class="line slide plain">${glyph(speaker(), 17)}${slider()}</div><h4>Output</h4>${[['laptop', 'MacBook Pro'], ['pods', 'AirPods Pro'], ['speaker', 'HomePod']].map(([icon, name]) => `<button type="button" class="line plain" data-out="${name}">${glyph(icon, 17)}<span>${name}</span>${name === output ? `<em class="yes">${glyph('tick', 13)}</em>` : ''}</button>`).join('')}`,
      battery: () => `${head('Battery', `${BATTERY}%`)}<dl><dt>Power source</dt><dd>Battery</dd><dt>Charge limit</dt><dd>${col.limit}%</dd><dt>Low Power Mode</dt><dd>Off</dd></dl><h4>Health</h4><dl><dt>Maximum capacity</dt><dd>100%</dd><dt>Charge cycles</dt><dd>6</dd><dt>Temperature</dt><dd>36 °C</dd></dl>`,
      wifi: () => `<header><button type="button" data-back aria-label="Back">${glyph('back', 13)}</button><b>Wi-Fi</b><button type="button" class="switch" role="switch" aria-checked="${wifi}" aria-label="Wi-Fi"></button></header>${wifi ? `<dl><dt>Signal</dt><dd>95% (-52 dBm)</dd><dt>Channel</dt><dd>36 (5 GHz)</dd><dt>Speed</dt><dd>1200 Mbit/s</dd></dl><h4>Networks</h4>${['Atelier', 'Atelier guests', 'Café du Marché'].map((name) => `<button type="button" class="line plain" data-net="${name}">${glyph('wifi', 15)}<span>${name}</span>${name === network ? `<em class="yes">${glyph('tick', 13)}</em>` : ''}</button>`).join('')}` : '<p>Wi-Fi is off.</p>'}`,
    };
    const draw = () => { body.innerHTML = views[at](); box.dataset.view = at; };
    box.addEventListener('input', (event) => {
      if (event.target.type !== 'range') return;
      col.level.muted = false;
      col.level.volume = event.target.value / 100;
      event.target.style.setProperty('--v', `${event.target.value}%`);
      const label = at === 'list' ? event.target.nextElementSibling : body.querySelector('header em');
      label.textContent = `${event.target.value}%`;
      one.querySelector('.ring').innerHTML = ring();
      tried('icon');
    });
    box.addEventListener('click', (event) => {
      const hit = (name) => event.target.closest(`[data-${name}]`)?.dataset[name];
      const was = at;
      if (event.target.closest('[data-back]')) at = 'list';
      else if (hit('line') && views[hit('line')]) at = hit('line');
      else if (hit('out')) output = hit('out');
      else if (hit('net')) network = hit('net');
      else if (event.target.closest('.switch')) wifi = !wifi;
      else return;
      sound.play('tick');
      tried('icon');
      draw();
      refresh();
      if (was !== at) body.animate?.([{ opacity: 0, transform: `translateX(${at === 'list' ? -14 : 14}px)` }, { opacity: 1, transform: 'none' }], { duration: 220, easing: 'cubic-bezier(0.22, 1, 0.36, 1)' });
    });
    draw();
    show(one, box, null);
  }
  let output = 'AirPods Pro';
  let network = 'Atelier';
  one.addEventListener('click', () => {
    col.unhint();
    if (panel?.from === one) { close(); return; }
    tried('icon');
    openPanel();
    tell('One panel for all of it. Open a line, or drag the volume and watch the four dots.');
  });

  // MARK: Drawers

  function openDrawers() {
    const box = h(`<div class="panel drawers" role="dialog" aria-label="All icons"><div class="stem"></div><header>${glyph('drawers', 15)}<b>All Icons</b><em>12 icons</em></header><div class="groups">${APPS.map(([name, icon, apps]) => `<section><h4>${glyph(icon, 12)}${name}<em>${apps.length}</em></h4><div>${apps.map(([app, mark, colour]) => `<button type="button" data-app="${app}"><i style="--c:${colour}">${glyph(mark, 16)}</i><span>${app}</span></button>`).join('')}</div></section>`).join('')}</div></div>`);
    box.addEventListener('click', (event) => {
      const app = event.target.closest('[data-app]');
      if (!app) return;
      sound.play('tick');
      app.firstElementChild.animate?.([{ transform: 'scale(1)' }, { transform: 'scale(0.82)' }, { transform: 'scale(1)' }], { duration: 260 });
      tell(`On your Mac, ${app.dataset.app} opens its own menu here, as it would from the menu bar.`);
    });
    show(drawer, box, null);
  }
  drawer.addEventListener('click', () => {
    col.unhint();
    if (panel?.from === drawer) { close(); return; }
    tried('drawers');
    openDrawers();
    tell('Twelve icons, sorted on their own, behind one. Click one of them.');
  });

  return {
    node, one, drawer, close, refresh,
    time(text) { $('.mb-time').textContent = text; },
    /** The icons of twelve apps crowd the bar, then go into their drawer. */
    crowd() {
      node.classList.add('crowded');
      drawer.hidden = false;
      extra.classList.remove('away');
      col.later(1300, () => { extra.classList.add('away'); sound.play('select'); });
    },
    scene(name) {
      close();
      one.hidden = name !== 'icon';
      $('.mb-std').hidden = name === 'icon';
      drawer.hidden = name !== 'drawers';
      node.classList.toggle('crowded', name === 'drawers');
      node.dataset.scene = name ?? '';
      refresh();
    },
  };
}
