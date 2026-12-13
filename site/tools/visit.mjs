// Visits the page as a person does: goes through the features of the demonstration Mac, tries each one with a real
// mouse, wheel and keyboard, and checks that the page marks it as tried. A picture of every feature goes to
// site/.shots/visit/.
// Usage: node tools/visit.mjs [--only desktop|laptop|tablet|phone]
import { mkdir, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { parseArgs } from 'node:util';
import { setTimeout as sleep } from 'node:timers/promises';
import { launchChrome } from './cdp.mjs';
import { SITE_DIR, startServer } from './serve.mjs';

const SIZES = {
  desktop: { width: 1440, height: 900, deviceScaleFactor: 1, mobile: false },
  laptop: { width: 1024, height: 700, deviceScaleFactor: 1, mobile: false },
  tablet: { width: 820, height: 1180, deviceScaleFactor: 1, mobile: true },
  phone: { width: 390, height: 844, deviceScaleFactor: 2, mobile: true },
};
const { values } = parseArgs({ options: { only: { type: 'string' } } });
const OUT = join(SITE_DIR, '.shots', 'visit');
await rm(OUT, { recursive: true, force: true });
await mkdir(OUT, { recursive: true });

/** The hands of a visitor on one page. */
function hands(page) {
  const mouse = (type, [x, y], pressed) => page.send('Input.dispatchMouseEvent', { type, x, y, button: pressed ? 'left' : 'none', buttons: pressed ? 1 : 0, clickCount: 1 });
  const at = (target) => Array.isArray(target) ? target : page.evaluate(`(() => {
    const box = document.querySelector(${JSON.stringify(target)})?.getBoundingClientRect();
    if (!box?.width) throw new Error('nothing to touch at ' + ${JSON.stringify(target)});
    return [box.left + box.width / 2, box.top + box.height / 2];
  })()`);
  const me = {
    at,
    async move(to) { await mouse('mouseMoved', await at(to)); },
    async click(target) { const spot = await at(target); await mouse('mouseMoved', spot); await mouse('mousePressed', spot, true); await mouse('mouseReleased', spot, true); await sleep(150); },
    async hold(target) { const spot = await at(target); await mouse('mouseMoved', spot); await mouse('mousePressed', spot, true); return spot; },
    async drag(from, to) { for (let i = 1; i <= 14; i++) { await mouse('mouseMoved', [from[0] + ((to[0] - from[0]) * i) / 14, from[1] + ((to[1] - from[1]) * i) / 14], true); await sleep(14); } },
    async drop(spot) { await mouse('mouseReleased', spot, true); await sleep(250); },
    key: (key, code, keyCode) => page.press(key, code, keyCode),
    async middle(dx = 0, dy = 0) { const [x, y] = await at('.mac'); return [x + dx, y + dy]; },
  };
  return me;
}

// What a visitor does with each feature, in the order of the page.
const TRIES = {
  music: (me) => me.click('.pg-home [data-ctl="next"]'),
  lock: async (me) => { const [x, y] = await me.at('.lock'); await me.click([x, y - (await me.at('.lock'))[1] + 70]); },
  agents: (me) => me.click('.pg-ask [data-answer="allow"]'),
  ai: (me) => me.click('[data-ask]'),
  prompter: (me) => me.click('[data-play]'),
  shelf: async (me) => { const from = await me.hold('.file[aria-label="Brief.pdf"] .thumb'); const [x, y] = await me.at('.isl'); await me.drag(from, [x, y + 14]); await sleep(300); await me.drop([x, y + 14]); },
  wheel: async (me) => {
    const from = await me.hold('.file[aria-label="Photo.heic"] .thumb'); const spot = await me.middle(0, 30);
    await me.drag(from, spot); await me.key('Shift', 'ShiftLeft', 16); await sleep(500);
    const to = [spot[0] + 64, spot[1] - 66]; await me.drag(spot, to); await sleep(150); await me.drop(to);
  },
  clipboard: (me) => me.click('.pg-clipboard li button'),
  volume: (me) => me.click('[data-key="louder"]'),
  icon: (me) => me.click('.mb-one'),
  drawers: async (me) => { await sleep(1900); await me.click('.mb-drawer'); },
  battery: (me) => me.click('[data-limit="90"]'),
  pli: async (me) => { await sleep(3600); const from = await me.hold('.pull'); const to = [from[0], from[1] + (await me.at('.mac'))[1] * 1.1]; await me.drag(from, to); await me.drop(to); },
  clock: async (me) => me.click(await me.middle()),
  look: (me) => me.click('[data-v="tinted"]'),
  scripts: async (me) => { await me.click('.win-term textarea'); await me.key('Enter', 'Enter', 13); },
};

const server = await startServer();
const chrome = await launchChrome();
let failures = 0;
try {
  for (const [name, size] of Object.entries(SIZES)) {
    if (values.only && values.only !== name) continue;
    const page = await chrome.newPage(size);
    await page.goto(server.url + '/');
    await sleep(1200);
    const me = hands(page);
    const problems = [];
    await page.screenshot(join(OUT, `${name}-0-welcome.png`));
    let number = 0;
    for (const [step, attempt] of Object.entries(TRIES)) {
      number += 1;
      await page.evaluate(`document.querySelector('[data-step="${step}"] button').click()`);
      await sleep(1100);
      try { await attempt(me); } catch (error) { problems.push(`${step}: ${error.message.split('\n')[0]}`); }
      await sleep(750);
      if (!(await page.evaluate(`document.querySelector('[data-step="${step}"]').classList.contains('done')`))) problems.push(`${step}: tried, but the page did not answer`);
      await page.screenshot(join(OUT, `${name}-${number}-${step}.png`));
    }
    // The wheel alone, from the top: every feature takes its turn, none is skipped.
    const order = Object.keys(TRIES);
    await page.evaluate(`scrollTo({ top: 0, behavior: 'instant' })`);
    await sleep(300);
    const seen = [];
    for (let i = 0; i < 160 && seen.length < order.length; i++) {
      await page.evaluate(`scrollBy({ top: innerHeight * 0.2, behavior: 'instant' })`);
      await sleep(40);
      const now = await page.evaluate(`document.querySelector('.feat.now')?.dataset.step ?? ''`);
      if (now && seen.at(-1) !== now) seen.push(now);
    }
    if (seen.join() !== order.join()) problems.push(`scrolling went through ${seen.join(', ')}`);
    problems.push(...page.problems, ...(await page.evaluate('[...window.__islet.csp, ...window.__islet.errors]')));
    console.log(`${name}: ${problems.length ? problems.length + ' problem(s)' : order.length + ' features tried, all answered'}`);
    for (const problem of problems) console.log('  - ' + problem);
    failures += problems.length;
    await page.close();
  }
} finally {
  await chrome.close();
  await server.close();
}
process.exitCode = failures ? 1 : 0;
