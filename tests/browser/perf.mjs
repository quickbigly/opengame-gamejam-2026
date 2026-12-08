// Web cost check for the release build (docs/plan-iso.md, step 4): sizes, cold load to the
// title, and frame pacing while walls build. Run from tests/browser: `node perf.mjs [--runs=3]
// [--headless] [--seconds=6]`. Headed by default, so Chrome draws on the real GPU (headless
// Chrome may fall back to software GL, which says nothing about players' frame rates).

import { stat, readdir } from "node:fs/promises";
import { gzipSync } from "node:zlib";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { BUILDS, serve, checkReceipt, launch, boot, summary, clickAt, press, sleep } from "./lib.mjs";

const arg = (name, fallback) => {
  const hit = process.argv.find(a => a.startsWith(`--${name}=`));
  return hit ? hit.split("=")[1] : fallback;
};
const RUNS = Number(arg("runs", 3));
const SECONDS = Number(arg("seconds", 6));
const HEADED = !process.argv.includes("--headless");
const dir = BUILDS.release;

const mb = n => (n / 1e6).toFixed(1) + " MB";
const pct = (xs, p) => xs[Math.min(xs.length - 1, Math.floor(p / 100 * xs.length))];

// --- Sizes ---
let wire = 0;
for (const name of await readdir(dir)) {
  const bytes = await readFile(join(dir, name));
  const zipped = [".wasm", ".pck", ".js", ".html"].some(e => name.endsWith(e)) ? gzipSync(bytes, { level: 6 }).length : bytes.length;
  wire += zipped;
  if (bytes.length > 100e3) console.log(`${name.padEnd(12)} ${mb(bytes.length).padStart(8)}  (${mb(zipped)} gzipped)`);
}
console.log(`over the wire, gzipped: ${mb(wire)}`);

const server = await serve(dir);
console.log(`build ${await checkReceipt(server.url, dir)}`);

const loads = [];
let frames = null;
let errors = [];
for (let r = 0; r < RUNS; r++) {
  const s = await launch({ headed: HEADED });
  try {
    loads.push(await boot(s.page, server.url));
    if (r === RUNS - 1) {
      frames = await play(s.page);
      errors = [...s.log.errors, ...s.log.failed, ...s.log.console.filter(l => l.startsWith("error"))];
    }
  } finally {
    await s.close();
  }
}
await server.close();

console.log(`load to title (s): ${loads.map(t => t.toFixed(2)).join(", ")}`);
if (frames) {
  const sorted = [...frames.dt].sort((a, b) => a - b);
  console.log(`frames while walls build: ${frames.dt.length} in ${SECONDS} s, walls started ${frames.walls}`);
  console.log(`  median ${pct(sorted, 50).toFixed(1)} ms, p99 ${pct(sorted, 99).toFixed(1)} ms, worst ${sorted.at(-1).toFixed(1)} ms, over 16.7 ms: ${sorted.filter(t => t > 16.7).length}, over 25 ms: ${sorted.filter(t => t > 25).length}`);
}
console.log(errors.length ? `errors:\n  ${errors.join("\n  ")}` : "no errors");

/** Starts a run and builds walls across the middle of the field while timing every frame. */
async function play(page) {
  await clickAt(page, 640, 360);  // a first click inside the frame, as a player would
  for (let i = 0; i < 20 && (await summary(page))?.screen !== "PLAYING"; i++) {
    await press(page, "Enter");
    await sleep(page, 400);
  }
  if ((await summary(page))?.screen !== "PLAYING") throw new Error(`never reached play: ${JSON.stringify(await summary(page))}`);
  await press(page, "Tab");  // hide the tips so clicks land on the board
  await sleep(page, 1000);
  await page.evaluate(() => {
    window.__dt = [];
    let last = performance.now();
    const tick = t => { window.__dt.push(t - last); last = t; window.__raf = requestAnimationFrame(tick); };
    window.__raf = requestAnimationFrame(tick);
  });
  // Spots around the board's middle; a click on a filled cell or a growing wall is just refused.
  const spots = [[600, 380], [690, 400], [560, 330], [720, 330], [640, 450], [520, 410], [760, 420], [640, 300]];
  let walls = 0;
  const end = Date.now() + SECONDS * 1000;
  while (Date.now() < end) {
    const [x, y] = spots[walls % spots.length];
    await clickAt(page, x, y);
    walls++;
    if (walls % 3 === 0) await press(page, "Space");  // turn: try both directions
    await sleep(page, 700);
    if ((await summary(page))?.screen !== "PLAYING") break;
  }
  const dt = await page.evaluate(() => { cancelAnimationFrame(window.__raf); return window.__dt.slice(1); });
  return { dt, walls };
}
