/* The file wheel. Where the petals sit and how they are cut comes from the app's own WheelLayout: up to eight petals in
   one ring, more in a second one around it, sides that keep the same gap all the way, true round corners. */
import { glyph } from '../glyphs.js';

const HOLE = 50, DEPTH = 78, SECOND = 66, GAP = 6, RIM = 8, LIMIT = 8;

function layout(count) {
  const end = HOLE + DEPTH;
  const ring = (n, inner, outer) => Array.from({ length: n }, (_, i) => ({ angle: Math.PI / 2 - i * (2 * Math.PI / n), span: 2 * Math.PI / n, inner, outer }));
  if (count <= LIMIT) return { petals: ring(count, HOLE, end), radius: end + RIM };
  const second = end + GAP, secondEnd = second + SECOND;
  const a = (HOLE + end) / 2, b = (second + secondEnd) / 2;
  const inside = Math.min(LIMIT, Math.max(4, Math.round(count * a / (a + b))));
  return { petals: [...ring(inside, HOLE, end), ...ring(count - inside, second, secondEnd)], radius: secondEnd + RIM };
}

const turn = 2 * Math.PI;
const apart = (a, b) => { const d = Math.abs(a - b) % turn; return Math.min(d, turn - d); };

/** A petal's outline, in the picture's axes: from the centre of the wheel, y down. */
function outline(p) {
  const half = GAP / 2;
  const width = 2 * (p.inner + (p.outer - p.inner) * 0.7) * Math.sin(Math.min(p.span, Math.PI) / 2);
  const big = Math.min(22, width * 0.28, (p.outer - p.inner) * 0.34);
  const small = Math.min(9, big * 0.5);
  const corner = (s, r, f, outside) => {
    const along = p.angle + s * p.span / 2;
    const u = [Math.cos(along), Math.sin(along)];
    const n = [s * Math.sin(along), -s * Math.cos(along)];
    const reach = outside ? r - f : r + f;
    const a = Math.sqrt(Math.max(0, reach * reach - (half + f) ** 2));
    const centre = [u[0] * a + n[0] * (half + f), u[1] * a + n[1] * (half + f)];
    const onArc = Math.atan2(centre[1], centre[0]);
    return { side: [u[0] * a + n[0] * half, u[1] * a + n[1] * half], arc: [Math.cos(onArc) * r, Math.sin(onArc) * r] };
  };
  const at = ([x, y]) => `${x.toFixed(2)} ${(-y).toFixed(2)}`;
  const o1 = corner(1, p.outer, big, true), o2 = corner(-1, p.outer, big, true);
  const i1 = corner(1, p.inner, small, false), i2 = corner(-1, p.inner, small, false);
  const round = (r, to, way = 1) => `A${r.toFixed(2)} ${r.toFixed(2)} 0 0 ${way} ${at(to)}`;
  return `M${at(i1.side)}L${at(o1.side)}${round(big, o1.arc)}${round(p.outer, o2.arc)}${round(big, o2.side)}L${at(i2.side)}${round(small, i2.arc)}${round(p.inner, i1.arc, 0)}${round(small, i1.side)}Z`;
}

export function createWheel(box, { sound }) {
  let open = null;

  const petalAt = (x, y) => {
    const { petals, radius } = open.layout;
    const distance = Math.hypot(x, y);
    if (distance < HOLE - RIM || distance > radius + 4) return -1;
    const angle = Math.atan2(-y, x);
    const rings = [...new Set(petals.map((p) => p.inner))].sort((a, b) => a - b);
    const inner = rings.filter((r) => distance >= r - GAP / 2).pop() ?? rings[0];
    let best = -1;
    petals.forEach((p, i) => { if (p.inner === inner && (best < 0 || apart(angle, p.angle) < apart(angle, petals[best].angle))) best = i; });
    return best;
  };

  const light = (index) => {
    if (!open || index === open.lit) return;
    open.lit = index;
    open.nodes.forEach((node, i) => node.classList.toggle('lit', i === index));
    open.middle.textContent = index < 0 ? open.rest : open.items[index].name;
    if (index >= 0) sound.play('tick');
  };

  const wheel = {
    get isOpen() { return !!open; },
    get kind() { return open?.kind; },
    /** Opens around a point of the screen. With `pick`, its petals are buttons; without, the drag decides. */
    open({ kind, items, x, y, width, height, top = 0, rest = '', pick = null }) {
      wheel.close(true);
      const shape = layout(items.length);
      const full = shape.radius * 2 + 12;
      const scale = Math.min(1, width / full, (height - top) / full);
      const reach = shape.radius * scale + 6;
      const cx = Math.max(reach, Math.min(width - reach, x));
      const cy = Math.max(top + reach, Math.min(height - reach, y));
      const side = shape.radius * 2;
      const node = document.createElement('div');
      node.className = 'wheel';
      node.style.cssText = `left:${cx}px;top:${cy}px;width:${side}px;height:${side}px;--s:${scale};--hole:${HOLE - RIM}px`;
      const petals = shape.petals.map((p, i) => {
        const r = p.inner + (p.outer - p.inner) * 0.54;
        const item = items[i];
        const lines = item.name.replace('…', '').split(' ').reduce((all, word) => {
          const last = all[all.length - 1];
          if (last && (last + word).length < 9) all[all.length - 1] = `${last} ${word}`; else all.push(word);
          return all;
        }, []);
        return `<g class="petal" data-i="${i}" ${pick ? `role="button" tabindex="0" aria-label="${item.name}"` : ''}><path d="${outline(p)}"/><foreignObject x="${(Math.cos(p.angle) * r - 44).toFixed(1)}" y="${(-Math.sin(p.angle) * r - 30).toFixed(1)}" width="88" height="60"><div class="petal-label">${item.glyph ? glyph(item.glyph, 17) : ''}${lines.map((line) => `<span>${line}</span>`).join('')}</div></foreignObject></g>`;
      }).join('');
      node.innerHTML = `<div class="wheel-glass"></div><svg viewBox="${-shape.radius} ${-shape.radius} ${side} ${side}" ${pick ? `role="group" aria-label="${kind}"` : 'aria-hidden="true"'}><defs><radialGradient id="lit" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="${shape.radius}"><stop offset="0.2" stop-color="#48a3ff"/><stop offset="1" stop-color="#0a7aff"/></radialGradient></defs>${petals}</svg><div class="wheel-middle"><span></span></div>`;
      box.append(node);
      open = { kind, items, node, layout: shape, scale, cx, cy, lit: -1, rest, middle: node.querySelector('.wheel-middle span'), nodes: [...node.querySelectorAll('.petal')] };
      open.middle.textContent = rest;
      requestAnimationFrame(() => node.classList.add('in'));
      sound.play('open');
      if (pick) {
        node.classList.add('picks');
        const choose = (event) => {
          const petal = event.target.closest('.petal');
          const item = petal && open?.items[Number(petal.dataset.i)];
          if (item) { wheel.close(); pick(item); }
        };
        node.addEventListener('click', choose);
        node.addEventListener('keydown', (event) => { if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); choose(event); } });
        node.addEventListener('pointermove', (event) => light(Number(event.target.closest?.('.petal')?.dataset.i ?? -1)));
        node.addEventListener('focusin', (event) => light(Number(event.target.closest('.petal')?.dataset.i ?? -1)));
      }
    },
    hover(x, y) { if (open) light(petalAt((x - open.cx) / open.scale, (y - open.cy) / open.scale)); },
    /** The petal under the pointer, if there is one, and the wheel goes. */
    drop() {
      const item = open && open.lit >= 0 ? open.items[open.lit] : null;
      wheel.close();
      return item;
    },
    close(now = false) {
      if (!open) return;
      const { node } = open;
      open = null;
      node.classList.remove('in');
      if (now) node.remove(); else setTimeout(() => node.remove(), 260);
    },
  };
  return wheel;
}
