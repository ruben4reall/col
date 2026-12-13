/* The demonstration Mac: a desktop, a menu bar, and Col in its notch, all of it at real size and in working order.
   Everything is laid out in points, like macOS, then scaled to the room the page has. */
import { glyph, has } from '../glyphs.js';
import { sound } from '../sound.js';
import { createSong, lyricsView } from './song.js';
import { createWheel } from './wheel.js';
import { createFold, fold } from './pli.js';
import { createPages } from './pages.js';
import { createMenuBar } from './menubar.js';

export const h = (html) => {
  const template = document.createElement('template');
  template.innerHTML = html.trim();
  return template.content.firstElementChild;
};
export const clamp = (x, low, high) => Math.max(low, Math.min(high, x));
const still = matchMedia('(prefers-reduced-motion: reduce)');
const touch = matchMedia('(hover: none) and (pointer: coarse)');

const SIZES = { small: [400, 130], compact: [440, 140], standard: [480, 152], large: [540, 172] };
const BAR = 32;

const SCRIPT = 'Good morning, everyone. Today we are introducing Col, the notch, made useful. It lives right under your camera, where your eyes already are. Your words go by at your own pace, so you keep looking at the people you talk to. Change this text, and it changes up there.';

export function createMac(screen, { tell, tried }) {
  screen.replaceChildren();
  screen.style.background = '#000';
  const mac = h('<div class="mac"></div>');
  screen.append(mac);
  const col = {
    screen, mac, tell, tried, sound, glyph, h, W: 0, H: 0, k: 1, narrow: false, scene: '',
    song: createSong(),
    look: { glass: 'liquid', size: 'standard', shape: 'notch' },
    level: { volume: 0.6, brightness: 0.85, muted: false },
    limit: 80,
    page: null,
    last: 'home',
  };
  const $ = (selector) => mac.querySelector(selector);
  const point = (event) => {
    const rect = mac.getBoundingClientRect();
    return { x: (event.clientX - rect.left) / col.k, y: (event.clientY - rect.top) / col.k };
  };
  /** Where an element is, in points. */
  const spot = (element) => {
    const rect = element.getBoundingClientRect(), base = mac.getBoundingClientRect();
    return { x: (rect.left + rect.width / 2 - base.left) / col.k, y: (rect.top + rect.height / 2 - base.top) / col.k, w: rect.width / col.k, h: rect.height / col.k };
  };
  const timers = new Set();
  /** Runs later, unless the feature changes first. */
  const later = (ms, fn) => { const id = setTimeout(() => { timers.delete(id); fn(); }, ms); timers.add(id); return id; };
  const forget = () => { timers.forEach(clearTimeout); timers.clear(); };
  Object.assign(col, { point, spot, later });

  // MARK: The desktop

  mac.append(
    h('<img class="wall" src="assets/try/wallpaper.webp" srcset="assets/try/wallpaper-small.webp 1100w, assets/try/wallpaper.webp 2200w" sizes="(max-width: 900px) 100vw, 70vw" alt="" draggable="false">'),
    h('<div class="files"></div>'),
    h('<div class="desk-words" aria-hidden="true"></div>'),
    h('<div class="wins"></div>'),
  );
  const filesBox = $('.files');
  const wins = $('.wins');
  const bar = createMenuBar(col);
  mac.append(bar.node);

  const files = [];
  function addFile({ name, icon, kind, size, fit = '', at = null }) {
    const node = h(`<button type="button" class="file ${fit}" aria-label="${name}"><span class="thumb"><img src="${icon}" alt="" draggable="false"></span><span class="label">${name}</span></button>`);
    const file = { name, icon, kind, size, fit, node, at };
    files.push(file);
    filesBox.append(node);
    placeFile(file);
    grab(file);
    return file;
  }
  function placeFile(file) {
    const home = files.indexOf(file);
    const { x, y } = file.at ?? (col.narrow
      ? { x: 46 + (home % 4) * 88, y: 258 + Math.floor(home / 4) * 92 }
      : { x: col.W - 56 - Math.floor(home / 5) * 92, y: 84 + (home % 5) * 98 });
    file.x = clamp(x, 40, col.W - 40);
    file.y = clamp(y, 70, col.H - 46);
    file.node.style.left = `${file.x}px`;
    file.node.style.top = `${file.y}px`;
  }
  function removeFile(file) {
    const index = files.indexOf(file);
    if (index < 0) return;
    files.splice(index, 1);
    file.node.classList.add('gone');
    setTimeout(() => file.node.remove(), 220);
  }
  Object.assign(col, { files, addFile, removeFile });

  // Windows: a title bar to hold them by, three buttons, and what they show.
  function makeWindow(id, title, body, width) {
    const node = h(`<section class="win win-${id}" data-win="${id}" aria-label="${title}" hidden><header><i></i><i></i><i></i><b>${title}</b></header><div class="win-body">${body}</div></section>`);
    node.style.width = `${width}px`;
    node.dataset.width = width;
    wins.append(node);
    const head = node.firstElementChild;
    head.addEventListener('pointerdown', (event) => {
      if (event.button) return;
      const from = point(event), x = node.offsetLeft, y = node.offsetTop;
      const move = (next) => {
        const to = point(next);
        node.style.left = `${clamp(x + to.x - from.x, 60 - node.offsetWidth, col.W - 60)}px`;
        node.style.top = `${clamp(y + to.y - from.y, BAR, col.H - 30)}px`;
      };
      const up = () => { head.removeEventListener('pointermove', move); };
      head.setPointerCapture(event.pointerId);
      head.addEventListener('pointermove', move);
      head.addEventListener('pointerup', up, { once: true });
      head.addEventListener('pointercancel', up, { once: true });
    });
    return node;
  }
  const note = makeWindow('note', 'Script.txt', '<textarea spellcheck="false" aria-label="The text of the note"></textarea>', 430);
  const term = makeWindow('term', 'col', '<div class="term" role="log"></div>', 470);
  const settings = makeWindow('settings', 'Appearance', '<div class="set"></div>', 440);
  const noteText = note.querySelector('textarea');
  noteText.value = SCRIPT;
  Object.assign(col, { note, noteText, term, settings });

  function showWindow(node, top = null) {
    node.hidden = false;
    const width = Math.min(Number(node.dataset.width), col.W - 16);
    node.style.width = `${width}px`;
    const tall = node.offsetHeight;
    const free = top ?? (col.page ? islandSize()[1] + 44 : Math.max(96, (col.H - tall) * 0.42));
    node.style.left = `${(col.W - width) / 2}px`;
    node.style.top = `${clamp(free, BAR + 8, Math.max(BAR + 8, col.H - tall - 14))}px`;
    node.classList.remove('in');
    void node.offsetWidth;
    node.classList.add('in');
  }
  const hideWindows = () => { for (const node of wins.children) { node.hidden = true; node.classList.remove('in'); } };
  Object.assign(col, { showWindow, hideWindows });

  // MARK: The island

  const notch = h('<div class="notch"></div>');
  const island = h(`<div class="isl" data-glass="liquid" data-shape="notch">
    <div class="isl-glass"></div><div class="isl-core"></div>
    <div class="isl-in"><div class="wings"></div><div class="isl-open"></div></div>
    <button type="button" class="isl-hit" aria-label="Open Col"></button>
  </div>`);
  mac.append(notch, island);
  const wings = island.querySelector('.wings');
  const hit = island.querySelector('.isl-hit');
  const acts = new Map();
  let shown = '';

  function islandSize() {
    if (col.page === 'prompt') return [Math.min(400, col.W - 24), 166];
    const [w, content] = SIZES[col.look.size];
    return [Math.min(w, col.W - 26), content + BAR];
  }
  const notchWidth = () => (col.narrow ? 150 : 185);

  /** What the closed island shows on each side of the camera: the activity that matters most. */
  function activity() {
    let best = null;
    for (const act of acts.values()) if (!best || act.order > best.order) best = act;
    return best;
  }
  function layout() {
    const shape = col.look.shape;
    island.dataset.glass = col.look.glass;
    island.dataset.shape = shape;
    notch.hidden = shape !== 'notch';
    notch.style.width = `${notchWidth()}px`;
    island.style.setProperty('--notch', `${notchWidth()}px`);
    const open = !!col.page;
    island.classList.toggle('open', open);
    island.dataset.page = col.page ?? '';
    hit.hidden = open;
    island.querySelector('.isl-open').inert = !open;
    mac.classList.toggle('island-open', open);
    let width, height, offset = 0;
    if (open) {
      [width, height] = islandSize();
    } else {
      const act = activity();
      const key = act ? `${act.id}:${act.key ?? ''}` : '';
      if (key !== shown) {
        shown = key;
        const next = act ? h(`<div class="wing-set"><div class="wing l">${act.left}</div><div class="wing r">${act.right}</div></div>`) : h('<div class="wing-set"></div>');
        wings.replaceChildren(next);
        act?.ready?.(next);
      }
      const [l, r] = act ? act.wings : [0, 0];
      const base = shape === 'notch' ? notchWidth() : shape === 'pill' ? 70 : 100;
      const room = (col.W - base) / 2 - 8;
      const left = Math.min(l, room), right = Math.min(r, room);
      width = base + left + right;
      offset = shape === 'notch' ? (right - left) / 2 : 0;
      height = shape === 'notch' ? BAR : shape === 'pill' ? 26 : 36;
    }
    // On whole pixels of the screen, so no edge is half lit.
    const grid = col.k * (devicePixelRatio || 1);
    const whole = (points) => Math.round(points * grid) / grid;
    island.style.setProperty('--w', `${whole(width)}px`);
    island.style.setProperty('--h', `${whole(height)}px`);
    island.style.setProperty('--x', `${whole((col.W - whole(width)) / 2 + offset)}px`);
    island.dataset.size = open && col.page !== 'prompt' ? col.look.size : '';
  }

  const pages = createPages(col, island.querySelector('.isl-open'));

  /** Shows something beside the camera, or takes it away. */
  function act(id, value) {
    if (value) acts.set(id, { id, ...value }); else acts.delete(id);
    layout();
  }
  function open(page, { quiet = true } = {}) {
    if (col.page === page) { layout(); return; }
    if (!col.page && !quiet) sound.play('open');
    col.page = page;
    if (pages.tabs.includes(page)) col.last = page;
    pages.show(page);
    layout();
  }
  function close() {
    if (!col.page) return;
    col.page = null;
    layout();
    pages.show(null);
  }
  hit.addEventListener('click', () => {
    unhint();
    open(activity()?.page ?? (col.scene === 'welcome' ? 'home' : col.last), { quiet: false });
    if (col.scene === 'welcome') tried('music');
  });
  Object.assign(col, { island, act, acts, open, close, layout, pages, islandSize, activity });

  // Music sits beside the camera whenever nothing else does; while the words are the subject, so do they.
  let lyricKey = '';
  function music() {
    const { song } = col;
    const words = col.scene === 'music' || col.scene === 'lock';
    const line = song.track.lines[song.line];
    const key = `${song.index}:${song.playing}:${words ? song.line : ''}`;
    if (key === lyricKey && acts.has('music')) return;
    lyricKey = key;
    act('music', {
      order: 1, key, page: 'home', wings: words ? [34, Math.min(170, 26 + line.text.length * 6.6)] : [32, 32],
      left: `<img class="mini" src="${song.track.cover}" alt="">`,
      right: words ? `<span class="mini-line">${line.text}</span>` : `<span class="eq${song.playing ? '' : ' off'}" style="--tint:${song.track.tint}"><i></i><i></i><i></i><i></i><i></i></span>`,
    });
  }
  col.song.on(music);

  /** A word beside the camera for a moment. */
  let flashing = 0;
  function flash(name, text, tint = '#fff') {
    act('flash', { order: 8, key: text, wings: [32, 22 + text.length * 7], left: `<span style="color:${tint}">${glyph(name, 15)}</span>`, right: `<span class="mini-line">${text}</span>` });
    clearTimeout(flashing);
    flashing = setTimeout(() => act('flash', null), 1900);
  }
  col.flash = flash;

  // MARK: Holding files

  const keysWheel = h(`<div class="keys-wheel" hidden>
    <span data-kind="convert"><kbd>⇧</kbd> Convert</span><span data-kind="tools"><kbd>⌘</kbd> Tools</span><span data-kind="actions"><kbd>⌃</kbd> Send on</span></div>`);
  const over = h('<div class="over"></div>');
  mac.append(keysWheel, over);
  const wheel = createWheel(over, { sound });
  const PICTURE = {
    convert: ['JPG', 'PNG', 'WEBP', 'TIFF', 'AVIF', 'GIF', 'BMP', 'PDF'].map((name) => ({ id: 'convert', name })),
    tools: [['Compress', 'compress'], ['Crop…', 'crop'], ['Annotate…', 'annotate'], ['Redact…', 'redact'], ['Adjust…', 'adjust'], ['Add Background…', 'background'], ['Resize…', 'resize'], ['Rotate 90°', 'rotate'], ['Strip Metadata', 'erase'], ['Extract Text', 'scan'], ['Compress to…', 'weight']].map(([name, icon]) => ({ id: name, name, glyph: icon })),
    actions: [['AirDrop', 'airdrop'], ['Copy', 'pages'], ['Copy Path', 'link'], ['Move to…', 'move'], ['Terminal', 'terminal'], ['Zip', 'zip'], ['Shelf', 'tray'], ['Float', 'float']].map(([name, icon]) => ({ id: name, name, glyph: icon })),
  };
  const DOCUMENT = {
    convert: ['PNG', 'JPG', 'DOCX', 'TXT', 'Markdown', 'PPTX', 'XLSX', 'SVG'].map((name) => ({ id: 'convert', name })),
    tools: [['Compress', 'compress'], ['Edit PDF…', 'annotate'], ['Organize…', 'grid'], ['Add Password', 'lock'], ['Split Pages', 'pages'], ['Rotate 90°', 'rotate'], ['Extract Text', 'scan'], ['Strip Metadata', 'erase']].map(([name, icon]) => ({ id: name, name, glyph: icon })),
    actions: PICTURE.actions,
  };
  const petals = (file, kind) => (file.kind === 'pdf' ? DOCUMENT : PICTURE)[kind];
  let held = null;

  function openWheel(kind, x, y, pick = null) {
    const file = held?.file ?? pick.file;
    close();
    wheel.open({ kind, items: petals(file, kind), x, y, width: col.W, height: col.H, top: BAR, rest: file.size, pick: pick && ((item) => use(file, item)) });
    for (const key of keysWheel.children) key.classList.toggle('on', key.dataset.kind === kind);
    unhint();
  }
  const closeWheel = () => { wheel.close(); for (const key of keysWheel.children) key.classList.remove('on'); };

  const SIZES_MADE = { JPG: '2.6 MB', PNG: '9.4 MB', WEBP: '1.5 MB', TIFF: '34.9 MB', AVIF: '920 KB', GIF: '6.2 MB', BMP: '36.6 MB', PDF: '2.7 MB', DOCX: '48 KB', TXT: '4 KB', Markdown: '4 KB', PPTX: '310 KB', XLSX: '12 KB', SVG: '96 KB' };
  /** What a petal does to a file. */
  function use(file, item) {
    closeWheel();
    const [stem] = file.name.split(/\.(?=[^.]+$)/);
    const ext = file.name.slice(stem.length);
    const make = (name, size, fit = file.fit) => {
      // To its left, or on a phone the next free place of the row.
      const taken = files.map((one) => one.x);
      const spotNear = col.narrow
        ? { x: [file.x + 88, file.x + 176, file.x - 88].find((x) => x > 40 && x < col.W - 40 && !taken.some((other) => Math.abs(other - x) < 50)) ?? file.x, y: file.y }
        : { x: file.x - 92, y: file.y };
      const made = addFile({ name, icon: file.icon, kind: name.endsWith('.pdf') ? 'pdf' : file.kind, size, fit, at: spotNear });
      made.node.classList.add('made');
      sound.play('allow');
      pages.result({ file: made, before: file.size, after: size });
      open('result');
      later(6500, () => { if (col.page === 'result') close(); });
      tried('wheel');
      tell(`${name} is beside the original, which has not changed. Undo is in the island.`);
    };
    switch (item.id) {
      case 'convert': { const end = { Markdown: 'md' }[item.name] ?? item.name.toLowerCase(); make(`${stem}.${end}`, SIZES_MADE[item.name]); break; }
      case 'Compress': make(`${stem} compressed${ext}`, file.kind === 'pdf' ? '140 KB' : '640 KB'); break;
      case 'Strip Metadata': make(`${stem} clean${ext}`, file.size); break;
      case 'Rotate 90°': make(`${stem} rotated${ext}`, file.size, 'turned'); break;
      case 'Zip': make(`${stem}.zip`, file.size); break;
      case 'Split Pages': make(`${stem} page 1${ext}`, '84 KB'); break;
      case 'Extract Text':
        if (file.kind === 'pdf') make(`${stem}.txt`, '4 KB'); else tell('No words in this photo. On a scan or a screenshot, they land in a text file.');
        break;
      case 'Shelf': pages.shelve(file); open('shelf'); tried('wheel'); tell('On the shelf. Drag it out again whenever you need it.'); break;
      case 'Copy': pages.copy({ image: file.icon, text: file.name, from: 'Finder' }); flash('pages', 'Copied'); tried('wheel'); tell('Copied, and kept in the clipboard of the island.'); break;
      case 'Copy Path': pages.copy({ text: `~/Desktop/${file.name}`, from: 'Finder' }); flash('link', 'Path copied'); tried('wheel'); tell('Its path is copied, ready for a terminal.'); break;
      case 'Float': floatPicture(file); tried('wheel'); tell('The picture stays above every window. Drag it around, double-click to send it away.'); break;
      case 'AirDrop': flash('airdrop', 'AirDrop', '#0a84ff'); tried('wheel'); tell('On your Mac, this opens AirDrop with the file in it.'); break;
      case 'Terminal': say(term, 'Desktop', [`<p><em>~/Desktop</em> <span class="caret"></span></p>`]); showWindow(term); tried('wheel'); tell('A terminal, in the folder of the file.'); break;
      case 'Move to…': tell('On your Mac, you choose the folder here.'); break;
      default: tell(`${item.name.replace('…', '')} opens in a window of its own on your Mac. The original stays as it is.`); tried('wheel');
    }
  }

  function floatPicture(file) {
    const node = h(`<div class="floating ${file.fit}" role="img" aria-label="${file.name}, floating above the windows"><img src="${file.icon}" alt="" draggable="false"></div>`);
    node.style.left = `${col.W * 0.5 - 90}px`;
    node.style.top = `${col.H * 0.45}px`;
    over.append(node);
    node.addEventListener('pointerdown', (event) => {
      const from = point(event), x = node.offsetLeft, y = node.offsetTop;
      node.setPointerCapture(event.pointerId);
      const move = (next) => { const to = point(next); node.style.left = `${x + to.x - from.x}px`; node.style.top = `${y + to.y - from.y}px`; };
      node.addEventListener('pointermove', move);
      node.addEventListener('pointerup', () => node.removeEventListener('pointermove', move), { once: true });
    });
    node.addEventListener('dblclick', () => node.remove());
  }

  /** Makes a file something to hold: press, move, let go. `from` is where it comes from, the desktop or the shelf. */
  function grab(file, node = file.node, from = 'desktop') {
    node.addEventListener('pointerdown', (event) => {
      if (event.button) return;
      const start = point(event);
      const origin = spot(node.querySelector('.thumb') ?? node);
      let ghost = null;
      let resting = 0;
      node.setPointerCapture(event.pointerId);
      const lift = () => {
        ghost = h(`<div class="ghost ${file.fit}"><span class="thumb"><img src="${file.icon}" alt=""></span></div>`);
        over.append(ghost);
        node.blur();
        node.classList.add('held');
        mac.classList.add('holding');
        held = { file, ...start };
        if (col.scene === 'wheel') keysWheel.hidden = false;
        sound.play('tick');
        unhint();
      };
      const move = (next) => {
        const at = point(next);
        if (!ghost) {
          if (Math.hypot(at.x - start.x, at.y - start.y) < 5) return;
          lift();
        }
        held.x = at.x; held.y = at.y;
        ghost.style.left = `${origin.x + at.x - start.x}px`;
        ghost.style.top = `${origin.y + at.y - start.y}px`;
        // A key held since before, or one of the key caps of the screen under the pointer.
        const cap = keysWheel.hidden ? null : [...keysWheel.children].find((key) => { const r = key.getBoundingClientRect(); return next.clientX > r.left && next.clientX < r.right && next.clientY > r.top && next.clientY < r.bottom; });
        if (cap && wheel.kind !== cap.dataset.kind) { openWheel(cap.dataset.kind, at.x, at.y - 170); return; }
        if (wheel.isOpen) { wheel.hover(at.x, at.y); return; }
        // Fingers have no keys: in the wheel's own turn, holding still opens it.
        clearTimeout(resting);
        if (col.scene === 'wheel' && next.pointerType !== 'mouse') resting = setTimeout(() => { if (held && !wheel.isOpen) openWheel('convert', held.x, held.y); }, 380);
        const near = Math.abs(at.x - col.W / 2) < 170 && at.y < (col.page === 'drop' ? islandSize()[1] + 14 : 70);
        if (near) { if (from === 'desktop') open('drop', { quiet: false }); } else if (col.page === 'drop' || (from === 'shelf' && at.y > islandSize()[1] + 20)) close();
      };
      const end = (next) => {
        clearTimeout(resting);
        node.removeEventListener('pointermove', move);
        node.removeEventListener('pointerup', end);
        node.removeEventListener('pointercancel', end);
        if (!ghost) { if (next.type === 'pointerup') tap(file, from); return; }
        const at = { x: held.x, y: held.y };
        held = null;
        keysWheel.hidden = true;
        node.classList.remove('held');
        mac.classList.remove('holding');
        ghost.remove();
        if (wheel.isOpen) {
          const item = wheel.drop();
          closeWheel();
          if (item) use(file, item);
        } else if (col.page === 'drop') {
          keep(file);
        } else if (from === 'shelf') {
          if (at.y > islandSize()[1]) { pages.unshelve(file); file.at = at; addBack(file); tell('Back on the desktop. On your Mac, it can go straight into any app.'); }
        } else if (next.type === 'pointerup') {
          file.at = { x: origin.x + at.x - start.x, y: origin.y + at.y - start.y + 8 };
          placeFile(file);
        }
      };
      node.addEventListener('pointermove', move);
      node.addEventListener('pointerup', end);
      node.addEventListener('pointercancel', end);
    });
    node.addEventListener('keydown', (event) => { if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); tap(file, from); } });
  }
  function keep(file) {
    removeFile(file);
    pages.shelve(file);
    open('shelf');
    sound.play('allow');
    tried('shelf');
    tell(`${file.name} waits in the notch. Drag it out again, or send it with AirDrop.`);
  }
  function addBack(file) { const made = addFile(file); made.node.classList.add('made'); }
  /** A click on a file does what its feature is about. */
  function tap(file, from) {
    if (from !== 'desktop') return;
    if (col.scene === 'shelf') { open('drop'); later(260, () => keep(file)); return; }
    if (col.scene === 'wheel') { const at = spot(file.node); openWheel('convert', at.x, at.y, { file }); return; }
    files.forEach((other) => other.node.classList.toggle('chosen', other === file));
  }
  Object.assign(col, { grab });

  const KEYS = { Shift: 'convert', Meta: 'tools', Alt: 'tools', Control: 'actions' };
  addEventListener('keydown', (event) => {
    if (held && KEYS[event.key]) {
      event.preventDefault();
      if (!event.repeat) { if (wheel.kind === KEYS[event.key]) closeWheel(); else openWheel(KEYS[event.key], held.x, held.y); }
      return;
    }
    if (event.key === 'Escape') { if (wheel.isOpen) closeWheel(); else if (col.page) close(); bar.close(); }
  });
  mac.addEventListener('contextmenu', (event) => event.preventDefault());
  mac.addEventListener('dragstart', (event) => event.preventDefault());

  addFile({ name: 'Brief.pdf', icon: 'assets/macos/brief-icon.png', kind: 'pdf', size: '310 KB', fit: 'paper' });
  addFile({ name: 'Photo.heic', icon: 'assets/try/photo.webp', kind: 'image', size: '1.8 MB' });

  // A press outside closes what is open, as on a Mac.
  mac.addEventListener('pointerdown', (event) => {
    unhint();
    const inside = event.target.closest('.isl, .panel, .mb-right, .win, .keys, .pull, .wheel, .file, .floating');
    if (!event.target.closest('.panel, .mb-right')) bar.close();
    if (wheel.isOpen && !event.target.closest('.wheel')) closeWheel();
    if (!inside && col.page && !lock.classList.contains('in')) close();
    if (!inside) files.forEach((file) => file.node.classList.remove('chosen'));
  });

  // MARK: The terminal

  function say(node, title, lines) {
    node.querySelector('header b').textContent = title;
    node.querySelector('.term').innerHTML = lines.join('');
  }
  const print = (html) => { const log = term.querySelector('.term'); const line = h(html); log.append(line); log.scrollTop = log.scrollHeight; return line; };

  // MARK: Keys, brightness, lock screen, clock, lid

  const dim = h('<div class="dim"></div>');
  const keys = h(`<div class="keys" hidden>
    ${[['darker', 'sun', 'F1', 'Less bright'], ['brighter', 'sun', 'F2', 'Brighter'], ['mute', 'speaker.mute', 'F10', 'Mute'], ['quieter', 'speaker.low', 'F11', 'Quieter'], ['louder', 'speaker', 'F12', 'Louder']].map(([id, icon, name, label]) => `<button type="button" data-key="${id}" aria-label="${label}">${glyph(icon, id === 'darker' ? 14 : 18)}<span>${name}</span></button>`).join('')}</div>`);
  const lock = h(`<div class="lock" aria-label="The Lock Screen"><img class="lock-wall" src="assets/try/wallpaper-small.webp" alt=""><div class="lock-date"></div><div class="lock-time"></div>
    <div class="lock-card"><div class="lock-words"></div><div class="lock-foot"><img class="cover" alt=""><div class="names"><b></b><span></span></div><div class="ctl"></div></div></div></div>`);
  const saver = h('<button type="button" class="saver" aria-label="Wake the Mac"><span class="saver-in"><span class="saver-date"></span><span class="saver-time"></span></span></button>');
  const canvas = h('<canvas class="fold" aria-hidden="true"></canvas>');
  const pull = h(`<button type="button" class="pull" hidden aria-label="Pull the lid down">${glyph('down', 22)}</button>`);
  const ring = h('<div class="hint" aria-hidden="true"><i></i></div>');
  mac.append(dim, keys, lock, saver, canvas, pull, ring);

  const controls = (box) => {
    for (const [name, label, go] of [['previous', 'Previous', () => col.song.skip(-1)], ['pause', 'Pause', () => col.song.toggle()], ['next', 'Next', () => col.song.skip(1)]]) {
      const button = h(`<button type="button" data-ctl="${name}" aria-label="${label}">${glyph(name, 20)}</button>`);
      button.addEventListener('click', () => { go(); sound.play('tick'); tried(col.scene === 'lock' ? 'lock' : 'music'); });
      box.append(button);
    }
    col.song.on((what) => {
      if (what === 'time') return;
      const button = box.querySelector('[data-ctl="pause"]');
      button.innerHTML = glyph(col.song.playing ? 'pause' : 'play', 20);
      button.setAttribute('aria-label', col.song.playing ? 'Pause' : 'Play');
    });
  };
  controls(lock.querySelector('.ctl'));
  pages.controls(controls);
  const lockWords = lyricsView(lock.querySelector('.lock-words'), col.song, { rest: 0.3, click: () => tried('lock') });
  const deskWords = lyricsView($('.desk-words'), col.song, { rest: 0 });
  col.song.on((what) => {
    if (what !== 'track') return;
    const { track } = col.song;
    lock.querySelector('.cover').src = track.cover;
    lock.querySelector('b').textContent = track.title;
    lock.querySelector('.names span').textContent = track.artist;
    lock.style.setProperty('--tint', track.tint);
  });
  lock.addEventListener('click', (event) => {
    if (event.target.closest('.lock-card')) return;
    lock.classList.remove('in');
    mac.classList.add('floating-words');
    deskWords.place();
    sound.play('open');
    tried('lock');
    tell('Unlocked. The same words can float on your desktop, above the wallpaper.');
  });

  // The gauge beside the camera, instead of a square in the middle of the screen.
  let gauging = 0;
  function gauge(kind) {
    const value = kind === 'brightness' ? col.level.brightness : col.level.muted ? 0 : col.level.volume;
    const icon = kind === 'brightness' ? 'sun' : value === 0 ? 'speaker.mute' : value < 0.5 ? 'speaker.low' : 'speaker';
    act('gauge', { order: 9, key: `${kind}${icon}`, wings: [34, 86], left: glyph(icon, 16), right: '<span class="gauge"><i></i></span>' });
    island.querySelector('.gauge i')?.style.setProperty('--v', value);
    clearTimeout(gauging);
    gauging = setTimeout(() => act('gauge', null), 1500);
    levels();
  }
  function levels() {
    dim.style.opacity = ((1 - col.level.brightness) * 0.82).toFixed(3);
    bar.refresh();
  }
  Object.assign(col, { gauge, levels });
  keys.addEventListener('click', (event) => {
    const key = event.target.closest('[data-key]')?.dataset.key;
    if (!key) return;
    const { level } = col;
    const step = 1 / 16;
    if (key === 'louder' || key === 'quieter') { level.muted = false; level.volume = clamp(level.volume + (key === 'louder' ? step : -step), 0, 1); }
    if (key === 'mute') level.muted = !level.muted;
    if (key === 'brighter' || key === 'darker') level.brightness = clamp(level.brightness + (key === 'brighter' ? step : -step), 0.06, 1);
    sound.play('tick');
    close();
    gauge(key === 'brighter' || key === 'darker' ? 'brightness' : 'volume');
    tried('volume');
  });
  // Holding a key repeats it.
  let repeating = 0;
  keys.addEventListener('pointerdown', (event) => {
    const button = event.target.closest('[data-key]');
    if (!button || button.dataset.key === 'mute') return;
    const start = setTimeout(() => { repeating = setInterval(() => button.click(), 90); }, 360);
    const stop = () => { clearTimeout(start); clearInterval(repeating); };
    addEventListener('pointerup', stop, { once: true });
    addEventListener('pointercancel', stop, { once: true });
  });

  // The time, everywhere it shows.
  function tickClock() {
    const now = new Date();
    const time = new Intl.DateTimeFormat(undefined, { hour: 'numeric', minute: '2-digit' }).formatToParts(now).filter((part) => !['dayPeriod'].includes(part.type)).map((part) => part.value).join('').trim();
    const long = new Intl.DateTimeFormat('en', { weekday: 'long', month: 'long', day: 'numeric' }).format(now);
    const short = new Intl.DateTimeFormat('en', { weekday: 'short', month: 'short', day: 'numeric' }).format(now).replace(',', '');
    saver.querySelector('.saver-time').textContent = time;
    saver.querySelector('.saver-date').textContent = long;
    lock.querySelector('.lock-time').textContent = time;
    lock.querySelector('.lock-date').textContent = long;
    bar.time(`${short}  ${new Intl.DateTimeFormat(undefined, { hour: 'numeric', minute: '2-digit' }).format(now)}`);
    saver.style.setProperty('--dx', `${((now.getMinutes() * 7) % 13 - 6) * 0.5}%`);
    saver.style.setProperty('--dy', `${((now.getMinutes() * 5) % 11 - 5) * 0.6}%`);
    setTimeout(tickClock, (60 - now.getSeconds()) * 1000 - now.getMilliseconds() + 30);
  }
  saver.addEventListener('click', () => {
    if (col.scene !== 'clock') return;
    saver.classList.toggle('in');
    sound.play('tick');
    tried('clock');
    tell(saver.classList.contains('in') ? 'Click to wake the Mac.' : 'Awake. On your Mac, it comes when you step away.');
  });

  // The lid.
  const folding = createFold(canvas);
  let angle = 110;
  let motion = 0;
  let captured = false;
  function setLid(value) {
    angle = clamp(value, 0, 110);
    const progress = fold(angle);
    if (progress > 0 && !captured) captured = folding.capture(screen, mac);
    if (progress <= 0) captured = false;
    canvas.classList.toggle('in', progress > 0);
    if (progress > 0) folding.draw(progress);
    pull.style.setProperty('--y', `${((110 - angle) / 110) * Math.max(0, col.H - 120)}px`);
    col.api.onLid?.(angle);
  }
  function swing(to, ms, done) {
    cancelAnimationFrame(motion);
    if (still.matches) { setLid(to); done?.(); return; }
    const from = angle;
    const start = performance.now();
    const step = (now) => {
      const t = clamp((now - start) / ms, 0, 1);
      setLid(from + (to - from) * (t < 0.5 ? 4 * t ** 3 : 1 - (-2 * t + 2) ** 3 / 2));
      if (t < 1) motion = requestAnimationFrame(step); else done?.();
    };
    motion = requestAnimationFrame(step);
  }
  const lidDone = () => {
    if (angle > 90) { swing(110, 200); return; }
    sound.play('open');
    tried('pli');
    tell('That is the whole effect: the desktop follows the lid, and unfolds when you open it again.');
    later(angle < 24 ? 700 : 250, () => swing(110, 1100));
  };
  pull.addEventListener('pointerdown', (event) => {
    cancelAnimationFrame(motion);
    const from = point(event).y, start = angle;
    pull.setPointerCapture(event.pointerId);
    const move = (next) => {
      setLid(start - ((point(next).y - from) / (col.H - 120)) * 110);
      if (angle < 60) tried('pli');
    };
    const up = () => { pull.removeEventListener('pointermove', move); lidDone(); };
    pull.addEventListener('pointermove', move);
    pull.addEventListener('pointerup', up, { once: true });
    pull.addEventListener('pointercancel', up, { once: true });
  });
  pull.addEventListener('keydown', (event) => {
    if (event.key !== 'Enter' && event.key !== ' ') return;
    event.preventDefault();
    swing(14, 1200, lidDone);
  });

  // MARK: The ring that says where to touch

  let hinting = 0;
  function hint(target, { to = null, after = 900 } = {}) {
    clearTimeout(hinting);
    hinting = setTimeout(() => {
      const node = typeof target === 'function' ? target() : target;
      if (!node || !node.getClientRects().length) return;
      const from = spot(node);
      ring.style.left = `${from.x}px`;
      ring.style.top = `${from.y}px`;
      ring.classList.toggle('drags', !!to);
      if (to) { const end = to(); ring.style.setProperty('--dx', `${end.x - from.x}px`); ring.style.setProperty('--dy', `${end.y - from.y}px`); }
      ring.classList.add('in');
    }, after);
  }
  function unhint() { clearTimeout(hinting); ring.classList.remove('in'); }
  Object.assign(col, { hint, unhint });

  // MARK: The features, one by one

  const agent = (state, mark) => act('agent', state && {
    order: 5, key: state, page: state === 'asks' ? 'ask' : null, wings: [34, 34],
    left: '<img class="mini" src="assets/try/claude.webp" alt="">', right: mark,
  });
  function request() {
    say(term, 'col', [
      '<p><em>~/code/col</em> claude</p>',
      '<p class="you">&gt; Push the release branch</p>',
      '<p>I will push main to GitHub.</p>',
      '<p><b>Bash</b>(git push origin main)</p>',
      '<p class="ask">Do you want to proceed?<br><button type="button" data-answer="allow">1. Yes</button><button type="button" data-answer="deny">2. No</button></p>',
    ]);
    agent('asks', `<span style="color:#ff9f0a">${glyph('hand', 16)}</span>`);
    open('ask');
    showWindow(term);
    hint(() => island.querySelector('[data-answer="allow"]'));
  }
  function answer(allowed) {
    if (!acts.has('agent')) return;
    unhint();
    sound.play(allowed ? 'allow' : 'deny');
    tried('agents');
    term.querySelector('.ask')?.remove();
    close();
    if (allowed) {
      agent('works', '<span class="spin"></span>');
      tell('Allowed, without leaving what you were doing.');
      later(1300, () => { print('<p class="dim">  main -&gt; main</p>'); print('<p>Done. The branch is on GitHub.</p>'); agent('done', `<span style="color:#30d158">${glyph('tick', 16)}</span>`); });
    } else {
      print('<p class="dim">  Denied from the notch</p>');
      print('<p>Understood. What should I do instead?</p>');
      agent('stopped', `<span style="color:#ff453a">${glyph('close', 14)}</span>`);
      tell('Denied. Claude Code stops and asks what to do instead.');
    }
    later(3600, () => { agent(null); print('<p><button type="button" data-again>Ask again</button></p>').querySelector('button').addEventListener('click', request); });
  }
  col.answer = answer;
  term.addEventListener('click', (event) => { const button = event.target.closest('[data-answer]'); if (button) answer(button.dataset.answer === 'allow'); });

  // A line of colctl, read as the real command reads it.
  const TINTS = { white: '#fff', green: '#30d158', orange: '#ff9f0a', red: '#ff453a', blue: '#0a84ff', purple: '#bf5af2', yellow: '#ffd60a', pink: '#ff375f', teal: '#40c8e0', gray: '#98989d' };
  const SYMBOLS = { 'hammer.fill': 'hammer', hammer: 'hammer', 'bolt.fill': 'bolt', timer: 'timer', terminal: 'terminal', 'cloud.fill': 'cloud', 'moon.fill': 'moon', 'music.note': 'music', 'photo.fill': 'photo', 'lock.fill': 'lock', paperplane: 'rocket', 'shippingbox.fill': 'box', sparkles: 'sparkles', cpu: 'chip', 'cup.and.saucer.fill': 'cup', 'sun.max.fill': 'sun' };
  function run(line) {
    const parts = [...line.matchAll(/"([^"]*)"|'([^']*)'|(\S+)/g)].map((m) => m[1] ?? m[2] ?? m[3]);
    if (parts[0] !== 'colctl') return `zsh: command not found: ${parts[0] ?? ''}`;
    const [, command, id] = parts;
    if (command === 'done' || command === 'remove') {
      if (!id) return `usage: colctl ${command} <id>`;
      if (command === 'remove') { act(`push`, null); return ''; }
      act('push', { order: 6, key: 'done', wings: [34, 34], left: `<span style="color:#30d158">${glyph('tick', 16)}</span>`, right: '' });
      later(1800, () => act('push', null));
      return '';
    }
    if (command !== 'push') return 'usage: colctl push <id> [--title T] [--symbol S] [--tint COLOR] [--progress 40%]';
    if (!id || id.startsWith('--')) return 'usage: colctl push <id> [--title T] …';
    const options = {};
    for (let i = 3; i < parts.length; i++) if (parts[i].startsWith('--')) { options[parts[i].slice(2)] = parts[i + 1]; i++; }
    const raw = options.progress ?? '';
    const progress = raw === '' ? null : clamp(raw.endsWith('%') ? parseFloat(raw) / 100 : parseFloat(raw), 0, 1) || 0;
    const tint = TINTS[options.tint] ?? (/^#[0-9a-f]{6}$/i.test(options.tint ?? '') ? options.tint : '#fff');
    const symbol = SYMBOLS[options.symbol] ?? (has(options.symbol ?? '') ? options.symbol : 'sparkles');
    const title = options.title ?? id;
    act('push', {
      order: 6, key: line, page: 'push', wings: [34, 34], left: `<span style="color:${tint}">${glyph(symbol, 17)}</span>`,
      right: progress === null ? `<span class="spin" style="color:${tint}"></span>` : `<span class="pie" style="--v:${progress * 100}%;color:${tint}"></span>`,
    });
    pages.push({ title, subtitle: options.subtitle ?? '', text: options.text ?? '', progress, tint, symbol });
    return '';
  }
  function prompt(value) {
    const line = print('<p class="type"><em>~</em> <span class="field"><textarea rows="2" spellcheck="false" autocapitalize="off" autocomplete="off" aria-label="A command"></textarea></span></p>');
    const input = line.querySelector('textarea');
    input.value = value;
    input.addEventListener('keydown', (event) => {
      event.stopPropagation();
      if (event.key !== 'Enter') return;
      event.preventDefault();
      enter();
    });
    const enter = () => {
      const typed = input.value;
      line.replaceWith(h(`<p><em>~</em> <span></span></p>`));
      const log = term.querySelector('.term');
      log.lastElementChild.querySelector('span').textContent = typed;
      const answerText = run(typed);
      if (answerText) print('<p class="dim"></p>').textContent = answerText;
      else { sound.play('allow'); tried('scripts'); tell(typed.includes(' push ') ? 'There it is, beside the camera. Click it to open it, or finish it with the next command.' : 'Done, and gone from the notch.'); }
      prompt(typed.startsWith('colctl push') ? 'colctl done build' : value).focus({ preventScroll: true });
    };
    term.enter = enter;
    return input;
  }

  // The settings window.
  const choices = [
    ['Liquid Glass', 'glass', [['liquid', 'Liquid'], ['transparent', 'Transparent'], ['tinted', 'Tinted'], ['black', 'Black']]],
    ['Size when open', 'size', [['small', 'Small'], ['compact', 'Compact'], ['standard', 'Standard'], ['large', 'Large']]],
    ['Where it sits', 'shape', [['notch', 'Notch'], ['pill', 'Pill'], ['below', 'Below the menu bar']]],
  ];
  const set = settings.querySelector('.set');
  for (const [title, key, options] of choices) {
    const row = h(`<div class="set-row"><span>${title}</span><div class="seg" role="group" aria-label="${title}">${options.map(([id, name]) => `<button type="button" data-v="${id}" aria-pressed="${col.look[key] === id}">${name}</button>`).join('')}</div></div>`);
    row.addEventListener('click', (event) => {
      const button = event.target.closest('[data-v]');
      if (!button) return;
      col.look[key] = button.dataset.v;
      row.querySelectorAll('[data-v]').forEach((other) => other.setAttribute('aria-pressed', String(other === button)));
      sound.play('select');
      tried('look');
      open(col.page ?? 'home');
      layout();
      pages.resized();
      setTimeout(() => pages.resized(), 520);
      // The window steps aside when the island comes down to it.
      const foot = islandSize()[1] + (col.look.shape === 'below' ? 40 : 0) + 34;
      settings.style.top = `${Math.min(Math.max(settings.offsetTop, foot), col.H - settings.offsetHeight - 8)}px`;
    });
    set.append(row);
  }
  col.openSettings = () => { close(); open('home'); showWindow(settings); };

  const noteFor = (title, text) => { note.querySelector('header b').textContent = title; if (text !== null) noteText.value = text; };
  let script = SCRIPT;
  noteText.addEventListener('input', () => { if (col.scene === 'prompter') { script = noteText.value; pages.script(script); tried('prompter'); } });

  const scenes = {
    welcome() { hint(island); },
    music() { open('home'); hint(() => island.querySelector('[data-ctl="pause"]')); },
    lock() { close(); lockWords.place(); lock.classList.add('in'); lockWords.place(); hint(() => lock.querySelector('[data-ctl="pause"]')); },
    agents() { request(); },
    ai() { open('ai'); hint(() => island.querySelector('.ask-field'), { after: 1400 }); },
    prompter() { noteFor('Script.txt', script); pages.script(script); open('prompt'); showWindow(note); hint(() => island.querySelector('[data-play]')); },
    shelf() { const file = files.find((one) => one.name === 'Brief.pdf'); if (file) hint(file.node.querySelector('.thumb'), { to: () => ({ x: col.W / 2, y: 30 }) }); else open('shelf'); },
    wheel() { const file = files.find((one) => one.name === 'Photo.heic'); if (file) hint(file.node.querySelector('.thumb'), { to: () => ({ x: col.W * 0.5, y: col.H * 0.55 }) }); },
    clipboard() { open('clipboard'); },
    volume() { keys.hidden = false; hint(() => keys.querySelector('[data-key="louder"]')); },
    icon() { hint(() => bar.one); },
    drawers() { bar.crowd(); hint(() => bar.drawer, { after: 2600 }); },
    battery() { open('battery'); hint(() => island.querySelector('[data-limit="90"]')); },
    pli() {
      pull.hidden = false;
      setLid(110);
      if (!still.matches) later(700, () => swing(46, 1300, () => later(150, () => swing(110, 1100))));
      hint(pull, { after: 3600, to: () => ({ x: col.W / 2, y: col.H * 0.6 }) });
    },
    clock() { saver.classList.add('in'); },
    look() { open('home'); showWindow(settings); hint(() => settings.querySelector('[data-v="transparent"]')); },
    scripts() {
      say(term, 'zsh', []);
      showWindow(term);
      prompt('colctl push build --title Build --symbol hammer.fill --tint orange --progress 40%');
      showWindow(term);
      if (!touch.matches) term.querySelector('textarea').focus({ preventScroll: true });
      hint(() => term.querySelector('.field'));
    },
  };

  function reset() {
    forget();
    unhint();
    cancelAnimationFrame(motion);
    closeWheel();
    close();
    hideWindows();
    bar.scene(null);
    for (const id of ['agent', 'push', 'gauge', 'flash']) acts.delete(id);
    keys.hidden = true;
    keysWheel.hidden = true;
    pull.hidden = true;
    canvas.classList.remove('in');
    angle = 110;
    captured = false;
    lock.classList.remove('in');
    saver.classList.remove('in');
    mac.classList.remove('floating-words');
    pages.pausePrompt();
    over.querySelectorAll('.floating').forEach((node) => node.remove());
    if (document.activeElement && mac.contains(document.activeElement)) document.activeElement.blur();
  }

  // MARK: The clock of it all

  let running = false;
  let before = 0;
  const frame = (now) => {
    if (!running) return;
    const seconds = Math.min(0.1, (now - before) / 1000);
    before = now;
    col.song.tick(seconds);
    pages.tick(seconds);
    requestAnimationFrame(frame);
  };
  const go = () => { if (running) return; running = true; before = performance.now(); requestAnimationFrame(frame); };
  let seen = true;
  document.addEventListener('visibilitychange', () => { running = false; if (!document.hidden && seen) go(); });

  function measure() {
    const w = screen.clientWidth, t = screen.clientHeight;
    col.k = w < 600 ? 1 : clamp((w - 30) / 770, 0.9, 1.5);
    col.W = w / col.k;
    col.H = t / col.k;
    col.narrow = col.W < 600;
    mac.style.width = `${col.W}px`;
    mac.style.height = `${col.H}px`;
    mac.style.transform = `scale(${col.k})`;
    mac.classList.toggle('narrow', col.narrow);
    mac.classList.toggle('roomy', col.W > 900);
    pages.arrange();
    files.forEach(placeFile);
    layout();
    for (const node of wins.children) if (!node.hidden) showWindow(node);
    lockWords.place();
    pages.resized();
  }

  // What is copied on the page lands in the clipboard of the island.
  document.addEventListener('copy', () => {
    if (!seen) return;
    const field = document.activeElement;
    const text = (String(getSelection()) || (field?.selectionStart !== undefined ? field.value.slice(field.selectionStart, field.selectionEnd) : '')).trim();
    if (!text) return;
    pages.copy({ text, from: 'This page' });
    if (col.scene === 'clipboard') { open('clipboard'); tried('clipboard'); tell('Here it is, at the top. Search it, or click a copy to take it again.'); sound.play('select'); } else flash('pages', 'Copied');
  });

  col.api = {
    measure,
    onLid: null,
    scene(name) {
      reset();
      col.scene = name;
      mac.dataset.scene = name;
      bar.scene(name);
      music();
      layout();
      scenes[name]?.();
    },
    ask(question) { open('ai'); unhint(); pages.ask(question); },
    lid(value) { cancelAnimationFrame(motion); forget(); unhint(); setLid(value); },
    lidDone,
    visible(value) {
      if (value === seen) return;
      seen = value;
      if (seen && !document.hidden) go(); else running = false;
    },
  };
  measure();
  levels();
  tickClock();
  go();
  return col.api;
}
