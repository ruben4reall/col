/* The open island: its tabs, its pages, and what they remember. */
import { glyph } from '../glyphs.js';
import { lyricsView } from './song.js';

const time = (seconds) => `${Math.floor(seconds / 60)}:${String(Math.floor(seconds % 60)).padStart(2, '0')}`;
const escape = (text) => text.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

const ANSWERS = [
  [/what is a col|a col\b|name/i, 'A col is the lowest point of a ridge between two summits: the place where the road crosses. Yours sits between the two halves of the menu bar.'],
  [/where|private|privacy|data|server/i, 'To the server you choose, on this Mac or another on your network, and nowhere else. Ollama, LM Studio, llama.cpp and any OpenAI-compatible server work.'],
  [/^(hi|hello|hey|salut|bonjour)\b/i, 'Hello. This page has no model behind it, so I say the same thing to everyone. Yours will have more to say.'],
  [/free|price|cost|pay/i, 'Col is free and open source, under the MIT License. There is nothing to buy in it.'],
  [/windows|linux/i, 'There is a preview for Windows and one for Linux, with music, lyrics, Claude Code and Codex. The AI page is on the Mac only for now.'],
];
const FALLBACK = 'This page has no model to ask, so this answer was written in advance. On your Mac, the model you run yourself answers here.';

export function createPages(col, box) {
  const { h, tell, tried, sound, song } = col;
  const tabs = ['home', 'battery', 'prompt', 'ai', 'shelf', 'clipboard', 'tools'];
  const names = { home: 'Home', battery: 'Battery', prompt: 'Prompter', ai: 'Your AI', shelf: 'Shelf', clipboard: 'Clipboard', tools: 'Tools' };
  const icons = { home: 'home', battery: 'battery', prompt: 'lines', ai: 'sparkles', shelf: 'tray', clipboard: 'pages', tools: 'grid' };

  // The bar beside the camera.
  const left = h('<nav class="tabs l" aria-label="Pages of the island"></nav>');
  const right = h('<div class="tabs r"></div>');
  const buttons = Object.fromEntries(tabs.map((id) => {
    const button = h(`<button type="button" aria-label="${names[id]}" title="${names[id]}">${glyph(icons[id], 16)}</button>`);
    button.addEventListener('click', () => { sound.play('tick'); col.unhint(); if (id === 'prompt') { col.open('prompt'); col.showWindow(col.note); } else col.open(id); });
    return [id, button];
  }));
  const gear = h(`<button type="button" aria-label="Settings" title="Settings">${glyph('gear', 16)}</button>`);
  gear.addEventListener('click', () => { sound.play('tick'); col.openSettings(); });
  box.append(left, right);

  const page = (id, html) => { const node = h(`<div class="pg pg-${id}" hidden>${html}</div>`); box.append(node); return node; };
  const nodes = {
    home: page('home', `<div class="now-playing"><div class="track"><img class="cover" alt=""><div class="names"><b></b><span></span></div></div>
      <div class="prog"><span class="past-time"></span><button type="button" class="seek" aria-label="Move in the song"><i></i></button><span class="left-time"></span></div><div class="ctl"></div></div><div class="words"></div>`),
    battery: page('battery', `<div class="card level"><div class="dial">${glyph('laptop', 22)}<i class="mark"></i></div><strong>71%</strong><b>On battery</b><span>20h left</span></div>
      <div class="card day"><header><b>24h</b><span>↓ 9%</span><span class="good">↑ 69%</span></header><svg viewBox="0 0 132 80" preserveAspectRatio="none" aria-hidden="true"><rect x="18" y="0" width="21" height="80" fill="#30d158" opacity="0.2"/><path class="limit" d="M0 16H132" stroke="#fff" stroke-opacity="0.45" stroke-dasharray="4 4" fill="none" vector-effect="non-scaling-stroke"/><path d="M18 71C26 64 30 52 33 48C37 42 36 24 39 16L80 17C100 19 112 22 132 23V80H18Z" fill="#fff" opacity="0.12"/><path d="M18 71C26 64 30 52 33 48C37 42 36 24 39 16L80 17C100 19 112 22 132 23" fill="none" stroke="#fff" stroke-width="1.8" vector-effect="non-scaling-stroke"/></svg></div>
      <div class="card limits"><span>Charge limit</span><strong>80%</strong><div class="picks" role="group" aria-label="Charge limit">${[80, 85, 90, 95, 100].map((n) => `<button type="button" data-limit="${n}" aria-pressed="${n === 80}">${n}</button>`).join('')}</div><button type="button" class="full">Charge to Full</button></div>`),
    prompt: page('prompt', `<div class="prompt-bar"><i></i><b></b><span></span><button type="button" data-play aria-label="Play">${glyph('play', 12)}</button><button type="button" data-pace aria-label="Change the pace"></button></div><div class="prompt-text"><p></p></div>`),
    ai: page('ai', `<div class="talk"><p class="asked"></p><p class="answered"></p></div><div class="ask-field"><span class="model"><img src="assets/try/ollama.webp" alt="">qwen3:8b</span><input type="text" placeholder="Ask qwen3:8b…" aria-label="Ask your model" autocomplete="off"><button type="button" aria-label="Send">${glyph('up', 14)}</button></div>`),
    shelf: page('shelf', `<div class="kept"></div><p class="none"><b>Drop files on the notch</b><span>They wait here until you drag them somewhere else.</span></p><div class="send"><button type="button" class="card airdrop"><i>${glyph('airdrop', 18)}</i>AirDrop</button><button type="button" class="clear">Clear</button></div>`),
    clipboard: page('clipboard', `<label class="search">${glyph('search', 13)}<input type="text" placeholder="Search your copies" aria-label="Search your copies" autocomplete="off"></label><ul></ul>`),
    tools: page('tools', `<div class="card focus"><div class="dial red">${glyph('timer', 16)}</div><div><b>Focus</b><strong>25:00</strong><span><button type="button" data-go aria-label="Start">${glyph('play', 11)}</button><button type="button" data-stop aria-label="Reset">${glyph('close', 11)}</button></span></div></div>
      <button type="button" class="card tool" data-tool="colour"><i>${glyph('dropper', 18)}</i><span>Pick a colour</span></button><button type="button" class="card tool" data-tool="mirror"><i>${glyph('mirror', 18)}</i><span>Mirror</span></button><button type="button" class="card tool" data-tool="awake" aria-pressed="false"><i>${glyph('cup', 18)}</i><span>Keep awake</span></button>`),
    ask: page('ask', `<div class="request"><header><span class="who"><img src="assets/try/claude.webp" alt=""><i>${glyph('hand', 10)}</i></span><b>col</b><em>Claude Code</em><span>Bash</span></header><code>git push origin main</code><footer><button type="button" class="yes" data-answer="allow">Allow</button><button type="button" data-answer="deny">Deny</button><button type="button" class="elsewhere">Answer in terminal</button></footer></div>`),
    drop: page('drop', `<div class="zone">${glyph('totray', 24)}<b>Drop files on the notch</b><span>They wait here until you drag them somewhere else.</span></div>`),
    result: page('result', `<span class="thumb"><img alt=""></span><div class="about"><b></b><span></span></div><nav><button type="button" data-do="shelf" aria-label="Keep on the shelf" title="Keep on the shelf">${glyph('totray', 15)}</button><button type="button" data-do="undo" aria-label="Undo: move it to the Trash" title="Undo: move it to the Trash">${glyph('undo', 15)}</button></nav>`),
    push: page('push', `<div class="card pushed"><i></i><div><b></b><span></span></div><strong></strong><div class="bar-line"><i></i></div></div>`),
  };

  // Home.
  const words = lyricsView(nodes.home.querySelector('.words'), song, { rest: 0.16, click: () => { sound.play('tick'); tried('music'); } });
  const q = (node, selector) => node.querySelector(selector);
  song.on((what) => {
    const { track } = song;
    if (what === 'track') {
      q(nodes.home, '.cover').src = track.cover;
      q(nodes.home, '.names b').textContent = track.title;
      q(nodes.home, '.names span').textContent = track.artist;
      nodes.home.style.setProperty('--tint', track.tint);
    }
    if (what === 'play') return;
    const past = time(song.time);
    const node = q(nodes.home, '.past-time');
    if (node.textContent !== past) { node.textContent = past; q(nodes.home, '.left-time').textContent = `-${time(track.length - song.time)}`; }
    q(nodes.home, '.seek i').style.width = `${((song.time / track.length) * 100).toFixed(2)}%`;
  });
  q(nodes.home, '.seek').addEventListener('click', (event) => {
    const rect = event.currentTarget.getBoundingClientRect();
    if (event.clientX) song.seek(((event.clientX - rect.left) / rect.width) * song.track.length);
    tried('music');
  });

  // Battery.
  const limit = (value) => {
    col.limit = value;
    nodes.battery.querySelectorAll('[data-limit]').forEach((button) => button.setAttribute('aria-pressed', String(Number(button.dataset.limit) === value)));
    q(nodes.battery, '.limits strong').textContent = `${value}%`;
    q(nodes.battery, '.mark').style.transform = `rotate(${value * 3.6}deg)`;
    q(nodes.battery, '.limit').setAttribute('d', `M0 ${(96 - value).toFixed(1)}H132`);
  };
  limit(80);
  nodes.battery.addEventListener('click', (event) => {
    const button = event.target.closest('[data-limit]');
    if (button) {
      limit(Number(button.dataset.limit));
      sound.play('select');
      tried('battery');
      tell(button.dataset.limit === '100' ? 'No limit: it charges all the way.' : `Plugged in, your Mac now stops at ${button.dataset.limit}%.`);
    } else if (event.target.closest('.full')) { sound.play('select'); tried('battery'); tell(`It charges to 100% this once, then goes back to ${col.limit}%.`); }
  });

  // Prompter: the words go by at the pace chosen, the line being read under the camera.
  const prompt = { words: [], at: 0, playing: false, pace: 140, line: -1, text: '' };
  const PACES = [100, 120, 140, 160, 180];
  function script(text) {
    prompt.text = text.trim() || 'Write something in the window below.';
    prompt.at = 0;
    layPrompt();
    drawPrompt();
  }
  function layPrompt() {
    const p = q(nodes.prompt, '.prompt-text p');
    p.innerHTML = prompt.text.split(/\s+/).map((word) => `<span>${escape(word)}</span>`).join(' ');
    prompt.words = [...p.children];
    prompt.line = -1;
  }
  function drawPrompt() {
    const index = Math.min(prompt.words.length - 1, Math.floor(prompt.at));
    const word = prompt.words[index];
    if (!word) return;
    if (word.offsetTop !== prompt.line) {
      prompt.line = word.offsetTop;
      q(nodes.prompt, '.prompt-text p').style.transform = `translateY(${-prompt.line}px)`;
      for (const one of prompt.words) one.className = one.offsetTop < prompt.line ? 'read' : '';
    }
    const total = (prompt.words.length / prompt.pace) * 60, past = (prompt.at / prompt.pace) * 60;
    q(nodes.prompt, 'b').textContent = time(past);
    q(nodes.prompt, '.prompt-bar span').textContent = `-${time(Math.max(0, total - past))}`;
    q(nodes.prompt, '[data-pace]').textContent = `${prompt.pace} wpm`;
  }
  function play(value) {
    prompt.playing = value;
    if (value && prompt.at >= prompt.words.length - 1) prompt.at = 0;
    const button = q(nodes.prompt, '[data-play]');
    button.innerHTML = glyph(value ? 'pause' : 'play', 12);
    button.setAttribute('aria-label', value ? 'Pause' : 'Play');
    nodes.prompt.classList.toggle('playing', value);
  }
  q(nodes.prompt, '[data-play]').addEventListener('click', () => {
    play(!prompt.playing);
    sound.play('tick');
    tried('prompter');
    if (prompt.playing) tell('It rolls at your pace. On your Mac, it can listen and keep to your voice.');
  });
  q(nodes.prompt, '[data-pace]').addEventListener('click', () => {
    prompt.pace = PACES[(PACES.indexOf(prompt.pace) + 1) % PACES.length];
    sound.play('tick');
    drawPrompt();
  });

  // AI.
  const field = q(nodes.ai, 'input');
  let writing = 0;
  function ask(question) {
    const text = question.trim();
    if (!text) return;
    clearInterval(writing);
    const answer = (ANSWERS.find(([test]) => test.test(text)) ?? [null, FALLBACK])[1].split(' ');
    const asked = q(nodes.ai, '.asked'), answered = q(nodes.ai, '.answered');
    asked.textContent = text;
    answered.textContent = '';
    answered.classList.add('thinking');
    field.value = '';
    field.placeholder = 'Ask a follow-up…';
    sound.play('select');
    tried('ai');
    let i = -6;
    writing = setInterval(() => {
      i += 1;
      if (i < 1) return;
      answered.classList.remove('thinking');
      answered.textContent = answer.slice(0, i).join(' ');
      if (i >= answer.length) clearInterval(writing);
    }, 70);
  }
  field.addEventListener('keydown', (event) => { event.stopPropagation(); if (event.key === 'Enter') ask(field.value); if (event.key === 'Escape') field.blur(); });
  q(nodes.ai, '.ask-field button').addEventListener('click', () => { if (field.value.trim()) ask(field.value); else field.focus({ preventScroll: true }); });

  // Shelf.
  let shelf = [];
  function drawShelf() {
    const kept = q(nodes.shelf, '.kept');
    kept.replaceChildren(...shelf.map((file) => {
      const node = h(`<button type="button" class="kept-file ${file.fit}" aria-label="${file.name}, on the shelf"><span class="thumb"><img src="${file.icon}" alt="" draggable="false"></span><span>${file.name}</span></button>`);
      col.grab(file, node, 'shelf');
      return node;
    }));
    nodes.shelf.classList.toggle('empty', !shelf.length);
  }
  function shelve(file) { if (!shelf.some((one) => one.name === file.name)) shelf = [...shelf, file].slice(-4); drawShelf(); }
  function unshelve(file) { shelf = shelf.filter((one) => one !== file); drawShelf(); }
  q(nodes.shelf, '.airdrop').addEventListener('click', () => { sound.play('allow'); tried('shelf'); tell('On your Mac, this opens AirDrop with what is on the shelf.'); });
  q(nodes.shelf, '.clear').addEventListener('click', () => {
    sound.play('tick');
    for (const file of shelf) if (!col.files.some((one) => one.name === file.name)) col.addFile({ ...file, at: null });
    shelf = [];
    drawShelf();
    tell('The shelf is empty. The files themselves never moved.');
  });
  drawShelf();

  // Clipboard.
  let copies = [
    { text: 'The notch, made useful.', from: 'TextEdit' },
    { image: 'assets/try/cover.webp', text: 'Image 800 × 800', from: 'Photos' },
    { text: 'Meet at 7, same place as last time?', from: 'Messages' },
  ];
  const search = q(nodes.clipboard, 'input');
  function drawCopies() {
    const wanted = search.value.trim().toLowerCase();
    const list = copies.filter((copy) => copy.text.toLowerCase().includes(wanted)).slice(0, 4);
    q(nodes.clipboard, 'ul').replaceChildren(...list.map((copy) => {
      const row = h(`<li><button type="button">${copy.image ? `<img src="${copy.image}" alt="">` : ''}<b></b><span></span></button></li>`);
      q(row, 'b').textContent = copy.text.replace(/\s+/g, ' ');
      q(row, 'span').textContent = copy.from;
      q(row, 'button').addEventListener('click', () => {
        sound.play('tick');
        tried('clipboard');
        if (!copy.image) navigator.clipboard?.writeText(copy.text).catch(() => {});
        const label = q(row, 'span');
        label.textContent = 'Copied';
        setTimeout(() => { label.textContent = copy.from; }, 1200);
        if (!copy.image) tell('Copied again. Paste it anywhere.');
      });
      return row;
    }), ...(list.length ? [] : [h('<li class="nothing">No copy has these words.</li>')]));
  }
  function copy(item) {
    copies = [item, ...copies.filter((one) => one.text !== item.text)].slice(0, 12);
    search.value = '';
    drawCopies();
  }
  search.addEventListener('input', () => { tried('clipboard'); drawCopies(); });
  search.addEventListener('keydown', (event) => event.stopPropagation());
  drawCopies();

  // Tools.
  const focus = { left: 1500, going: false };
  const drawFocus = () => {
    q(nodes.tools, '.focus strong').textContent = time(Math.ceil(focus.left));
    q(nodes.tools, '.dial').style.setProperty('--v', `${((focus.left / 1500) * 100).toFixed(2)}%`);
    const button = q(nodes.tools, '[data-go]');
    if (button.dataset.state !== String(focus.going)) { button.dataset.state = focus.going; button.innerHTML = glyph(focus.going ? 'pause' : 'play', 11); button.setAttribute('aria-label', focus.going ? 'Pause' : 'Start'); }
  };
  q(nodes.tools, '[data-go]').addEventListener('click', () => { focus.going = !focus.going; sound.play('select'); drawFocus(); });
  q(nodes.tools, '[data-stop]').addEventListener('click', () => { focus.going = false; focus.left = 1500; sound.play('tick'); drawFocus(); });
  nodes.tools.addEventListener('click', async (event) => {
    const tool = event.target.closest('[data-tool]');
    if (!tool) return;
    sound.play('select');
    const label = q(tool, 'span');
    if (tool.dataset.tool === 'awake') {
      const on = tool.getAttribute('aria-pressed') !== 'true';
      tool.setAttribute('aria-pressed', String(on));
      tell(on ? 'Your Mac would now stay awake until you say otherwise.' : 'Back to its usual sleep.');
    } else if (tool.dataset.tool === 'mirror') tell('On your Mac, this opens the camera for a look before the call. Not on a web page.');
    else if ('EyeDropper' in window) {
      try { const { sRGBHex } = await new window.EyeDropper().open(); label.textContent = sRGBHex.toUpperCase(); tool.style.setProperty('--pick', sRGBHex); copy({ text: sRGBHex.toUpperCase(), from: 'Pick a colour' }); tell('Picked, and copied to the clipboard of the island.'); } catch {}
    } else tell('On your Mac, this picks any pixel of the screen and copies its colour.');
  });
  drawFocus();

  // Claude Code's request.
  nodes.ask.addEventListener('click', (event) => {
    const button = event.target.closest('[data-answer]');
    if (button) col.answer(button.dataset.answer === 'allow');
    else if (event.target.closest('.elsewhere')) { col.close(); sound.play('tick'); tell('The same question waits in the terminal. Answer it there.'); }
  });

  // What the wheel made.
  let made = null;
  function result({ file, before, after }) {
    made = file;
    nodes.result.className = `pg pg-result ${nodes.result.hidden ? '' : 'on'} ${file.fit}`;
    q(nodes.result, 'img').src = file.icon;
    q(nodes.result, 'b').textContent = file.name;
    q(nodes.result, '.about span').textContent = before === after ? after : `${before}, now ${after}`;
    q(nodes.result, 'nav').hidden = false;
  }
  nodes.result.addEventListener('click', (event) => {
    const what = event.target.closest('[data-do]')?.dataset.do;
    if (!what || !made) return;
    sound.play('tick');
    if (what === 'shelf') { col.removeFile(made); shelve(made); col.open('shelf'); return; }
    col.removeFile(made);
    q(nodes.result, '.about span').textContent = 'In the Trash';
    q(nodes.result, 'nav').hidden = true;
    tell('In the Trash. The original was never touched.');
    col.later(1300, () => col.close());
  });

  // What a script sent.
  function push({ title, subtitle, text, progress, tint, symbol }) {
    const node = nodes.push;
    node.style.setProperty('--tint', tint);
    q(node, '.pushed > i').innerHTML = glyph(symbol, 22);
    q(node, 'b').textContent = title;
    q(node, 'div span').textContent = subtitle || text || 'From a script';
    q(node, 'strong').textContent = progress === null ? '' : `${Math.round(progress * 100)}%`;
    q(node, '.bar-line').hidden = progress === null;
    q(node, '.bar-line i').style.width = `${(progress ?? 0) * 100}%`;
  }

  let current = null;
  const api = {
    tabs, script, ask, shelve, unshelve, copy, result, push,
    controls(make) { make(q(nodes.home, '.ctl')); },
    pausePrompt() { play(false); },
    show(id) {
      for (const [name, node] of Object.entries(nodes)) {
        const on = name === id;
        if (on) { node.hidden = false; void node.offsetWidth; }
        node.classList.toggle('on', on);
        if (!on && !node.hidden) setTimeout(() => { if (!node.classList.contains('on')) node.hidden = true; }, 240);
      }
      for (const [name, button] of Object.entries(buttons)) button.setAttribute('aria-current', name === id ? 'page' : 'false');
      current = id;
      if (id === 'prompt') { if (!prompt.words.length) script(col.noteText.value); else { prompt.line = -1; drawPrompt(); } } else if (prompt.playing) play(false);
      if (id === 'home') words.place();
    },
    resized() { words.place(); prompt.line = -1; if (current === 'prompt') drawPrompt(); },
    arrange() {
      const first = col.narrow ? tabs.slice(0, 4) : tabs.slice(0, 5);
      left.replaceChildren(...first.map((id) => buttons[id]));
      right.replaceChildren(...tabs.filter((id) => !first.includes(id)).map((id) => buttons[id]), gear);
    },
    tick(seconds) {
      if (focus.going) {
        focus.left = Math.max(0, focus.left - seconds);
        if (!focus.left) { focus.going = false; focus.left = 1500; }
        if (current === 'tools') drawFocus();
      }
      if (prompt.playing) {
        prompt.at += (seconds * prompt.pace) / 60;
        if (prompt.at >= prompt.words.length) { play(false); prompt.at = 0; prompt.line = -1; }
        drawPrompt();
      }
    },
  };
  return api;
}
