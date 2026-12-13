/* Sounds, synthesized: a click, a selection, an opening, an answer. Nothing to download, and nothing plays before the
   visitor's first click, as browsers require. The speaker in the bar turns them off, and the choice is remembered. */
let ctx = null;
let out = null;
let enabled = true;
try { enabled = localStorage.getItem('col-sound') !== 'off'; } catch {}

function start() {
  if (ctx) return ctx;
  // A browser refuses to start sound before a gesture, and warns: wait for one.
  if (navigator.userActivation && !navigator.userActivation.hasBeenActive) return null;
  const Context = window.AudioContext || window.webkitAudioContext;
  if (!Context) return null;
  ctx = new Context();
  const compressor = ctx.createDynamicsCompressor();
  compressor.threshold.value = -18;
  compressor.ratio.value = 4;
  out = ctx.createGain();
  out.gain.value = 0.55;
  out.connect(compressor).connect(ctx.destination);
  return ctx;
}

function tone(frequency, { at = 0, length = 0.12, peak = 0.08, type = 'sine', glide = null, attack = 0.004 } = {}) {
  const t = ctx.currentTime + at;
  const osc = ctx.createOscillator();
  const gain = ctx.createGain();
  osc.type = type;
  osc.frequency.setValueAtTime(frequency, t);
  if (glide) osc.frequency.exponentialRampToValueAtTime(glide, t + length * 0.8);
  gain.gain.setValueAtTime(0.0001, t);
  gain.gain.exponentialRampToValueAtTime(peak, t + attack);
  gain.gain.exponentialRampToValueAtTime(0.0001, t + length);
  osc.connect(gain).connect(out);
  osc.start(t);
  osc.stop(t + length + 0.02);
}

function noise({ at = 0, length = 0.02, peak = 0.05, from = 3000, to = null, q = 0.8 } = {}) {
  const t = ctx.currentTime + at;
  const frames = Math.ceil(ctx.sampleRate * length);
  const buffer = ctx.createBuffer(1, frames, ctx.sampleRate);
  const data = buffer.getChannelData(0);
  for (let i = 0; i < frames; i++) data[i] = Math.random() * 2 - 1;
  const source = ctx.createBufferSource();
  source.buffer = buffer;
  const filter = ctx.createBiquadFilter();
  filter.type = 'bandpass';
  filter.Q.value = q;
  filter.frequency.setValueAtTime(from, t);
  if (to) filter.frequency.exponentialRampToValueAtTime(to, t + length);
  const gain = ctx.createGain();
  gain.gain.setValueAtTime(0.0001, t);
  gain.gain.exponentialRampToValueAtTime(peak, t + Math.min(0.01, length / 3));
  gain.gain.exponentialRampToValueAtTime(0.0001, t + length);
  source.connect(filter).connect(gain).connect(out);
  source.start(t);
}

const voices = {
  // A soft glass tap.
  tick() { noise({ length: 0.018, peak: 0.05, from: 4200, q: 1.2 }); tone(2400, { length: 0.05, peak: 0.035 }); },
  // Two partials, the second a fifth above, falling slightly: something being chosen.
  select() { tone(880, { length: 0.11, peak: 0.05, glide: 840 }); tone(1320, { length: 0.09, peak: 0.025, glide: 1260 }); noise({ length: 0.012, peak: 0.03, from: 5000 }); },
  // Air rising, the island opening.
  open() { noise({ length: 0.24, peak: 0.045, from: 500, to: 2600, q: 0.7 }); tone(330, { length: 0.2, peak: 0.04, glide: 660 }); },
  // A bright two-note chime.
  allow() { tone(1318.5, { length: 0.36, peak: 0.06 }); tone(1975.5, { at: 0.075, length: 0.42, peak: 0.055 }); tone(2637, { at: 0.075, length: 0.2, peak: 0.012 }); },
  // Two low notes, falling.
  deny() { tone(392, { length: 0.2, peak: 0.07, type: 'triangle' }); tone(293.7, { at: 0.11, length: 0.26, peak: 0.07, type: 'triangle' }); },
  on() { tone(660, { length: 0.08, peak: 0.05 }); tone(990, { at: 0.06, length: 0.12, peak: 0.05 }); },
};

export const sound = {
  get enabled() { return enabled; },
  set enabled(value) {
    enabled = value;
    try { localStorage.setItem('col-sound', value ? 'on' : 'off'); } catch {}
  },
  play(name) {
    if (!enabled || !voices[name] || !start()) return;
    if (ctx.state === 'suspended') ctx.resume();
    voices[name]();
  },
};
