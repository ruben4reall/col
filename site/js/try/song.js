/* The song that plays on the demonstration Mac: two tracks made up for Col's demos, with words written for them, so no
   one's work is shown. There is no sound: the island shows what a player would tell it. */
const repeat = (lines, { first, every, loop, length }) => {
  const out = [];
  for (let start = first; start < length - 6; start += loop) {
    lines.forEach((text, i) => { const at = start + i * every; if (at < length - 4) out.push({ at, end: at + every, text }); });
  }
  return out;
};

export const tracks = [
  {
    title: 'Golden Hour', artist: 'Sunset Avenue', cover: 'assets/try/cover.webp', length: 213, tint: '#f0626b',
    lines: repeat(['Streetlights waking one by one', 'We drive into the golden hour', 'Windows down and nowhere to be', 'Into the blue', 'Hold the light', 'Before the city turns to blue', 'Every song sounds like a summer', 'Every road leads back to you'],
      { first: 0.2, every: 2.6, loop: 26, length: 213 }),
  },
  {
    title: 'Midnight Pass', artist: 'The Harbour Lights', cover: 'assets/try/photo.webp', length: 214, tint: '#3fb6c6',
    lines: repeat(['Streetlights hum along the bay', 'Every road runs out to sea', 'I kept the map you threw away', 'It only ever pointed here', 'We climb the pass at midnight', 'With the city at our backs', 'Two small lights on the mountain', 'Waiting for the dawn to crack', 'Hold on, hold on', "The summit's just a breath away"],
      { first: 0.4, every: 3.4, loop: 40, length: 214 }),
  },
];

/** When each word of a line starts and ends, from 0 to 1: longer words take longer to sing. */
export function words(text) {
  const list = text.split(' ');
  const weights = list.map((word) => word.length + 2);
  const total = weights.reduce((a, b) => a + b, 0);
  let at = 0;
  return list.map((word, i) => { const from = at / total; at += weights[i]; return { word, from, to: at / total }; });
}

export function createSong() {
  const listeners = new Set();
  const song = {
    index: 0, time: 6, playing: true,
    get track() { return tracks[song.index]; },
    /** The line being sung, or the last one sung. */
    get line() {
      const { lines } = song.track;
      let found = 0;
      for (let i = 0; i < lines.length && lines[i].at <= song.time; i++) found = i;
      return found;
    },
    on(fn) { listeners.add(fn); fn('track'); },
    emit(what) { listeners.forEach((fn) => fn(what)); },
    toggle() { song.playing = !song.playing; song.emit('play'); },
    skip(step) {
      if (step < 0 && song.time > 3) { song.seek(0); return; }
      song.index = (song.index + step + tracks.length) % tracks.length;
      song.time = 0;
      song.playing = true;
      song.emit('track');
    },
    seek(time) { song.time = Math.max(0, Math.min(song.track.length - 1, time)); song.emit('time'); },
    tick(seconds) {
      if (!song.playing) return;
      song.time += seconds;
      if (song.time >= song.track.length) song.skip(1);
      else song.emit('time');
    },
  };
  return song;
}

/** The words of the song in a box, the line being sung filling as it goes. A click on a line goes to it. */
export function lyricsView(box, song, { rest = 0.14, click = null } = {}) {
  const list = document.createElement('ol');
  box.append(list);
  let items = [];
  let current = -1;
  const build = () => {
    current = -1;
    items = song.track.lines.map((line) => {
      const li = document.createElement('li');
      const button = document.createElement('button');
      button.type = 'button';
      button.tabIndex = -1;
      const parts = words(line.text).map((part, i, all) => {
        const span = document.createElement('span');
        span.textContent = part.word + (i < all.length - 1 ? ' ' : '');
        button.append(span);
        return { ...part, span };
      });
      button.addEventListener('click', () => { song.seek(line.at); click?.(); });
      li.append(button);
      list.append(li);
      return { li, line, parts };
    });
  };
  const place = () => {
    const item = items[current];
    if (item) list.style.transform = `translateY(${(box.clientHeight * rest - item.li.offsetTop).toFixed(1)}px)`;
  };
  song.on((what) => {
    if (what === 'track') { list.replaceChildren(); build(); }
    if (what === 'play') return;
    const now = song.line;
    if (now !== current) {
      current = now;
      items.forEach((item, i) => {
        const gap = i - now;
        item.li.className = gap === 0 ? 'now' : gap < 0 ? 'sung' : gap < 4 ? `next-${gap}` : 'later';
      });
      place();
    }
    const { line, parts } = items[now];
    const progress = Math.max(0, Math.min(1, (song.time - line.at) / ((line.end - line.at) * 0.92)));
    for (const part of parts) {
      part.span.style.setProperty('--f', `${Math.max(0, Math.min(100, ((progress - part.from) / (part.to - part.from)) * 100)).toFixed(1)}%`);
    }
  });
  return { place };
}
