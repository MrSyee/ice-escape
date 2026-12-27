// PixelFX 5294518: copy to src/fx/ice/ice-arrival.js. Render ice/ice-arrival --sheet,
// then --opts '{"perfect":true}' for ice-arrival-gold.png (same frame layout).
// pickups/collect-burst inspired the quick pulse and braking, curved trails.
import { Rng, TAU, star, ease, fit, WHITE } from "../../core/index.js";

export const meta = {
  name: "Ice arrival", desc: "A clear centre framed by a ripple and a spray of glinting stars.",
  tags: ["ice", "pickup", "sparkle"], size: [144, 144], origin: [72, 72],
  duration: 0.54, fps: 30, loop: false, bg: "light",
  options: { seed: 37, perfect: false, palette: ["#1676ba", "#42d9ff", "#daffff"] },
};

export function draw(p, t, o) {
  const rng = new Rng(o.seed);
  const [edge, bright, core] = fit(o.perfect ? ["#d8770a", "#ffbd21", "#fff696"] : o.palette, 3);
  if (t < 0.24) {
    const u = t / 0.24, r = 14 + 24 * ease.outCubic(u);
    p.glowRing(0, 0, r, 7, bright, 0.38 * (1 - u));
    p.ring(0, 0, r, 5 * (1 - u), edge, 0.6 * (1 - u));
    p.ring(0, 0, r - 1, 2.5 * (1 - u), WHITE, 1 - u);
  }
  const count = o.perfect ? 14 : 11;
  for (let i = 0; i < count; i++) {
    const a = (i + rng.range(-0.12, 0.12)) * TAU / count;
    const turn = rng.range(-0.29, 0.29);
    const delay = rng.range(0, 0.065), life = rng.range(0.35, 0.465);
    const distance = rng.range(24, 39), big = i % 3 === 0;
    const u = (t - delay) / life;
    if (u <= 0 || u >= 1) continue;
    const point = v => {
      const r = 15 + distance * ease.outCubic(v);
      return [Math.cos(a + turn * v) * r, Math.sin(a + turn * v) * r - 16 * v + 10 * v * v];
    };
    const [x, y] = point(u);
    const alpha = Math.min(1, (1 - u) * 3);
    if (u < 0.55) {
      const [tx, ty] = point(Math.max(0, u - 0.15));
      p.beam(tx, ty, x, y, 2.8, bright, 1 - u * 1.8);
      p.line(tx, ty, x, y, WHITE, 1 - u * 1.8);
    }
    const r = (big ? 8 : 4.5) * Math.sin(Math.PI * u) ** 0.7;
    const shape = o.perfect && big ? 5 : 4;
    const angle = -Math.PI / 2 + turn * (u - 0.5) * 3;
    p.glow(x, y, r * 1.65, bright, alpha * 0.32);
    p.poly(star(x, y, r * 0.59, r + 1, shape, angle), edge, alpha);
    p.poly(star(x, y, r * 0.44, r, shape, angle), big ? bright : WHITE, alpha);
    p.circle(x, y, r * 0.26, big ? core : WHITE, alpha);
  }
}
