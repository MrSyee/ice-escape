// PixelFX one-shot. Use the two outward dust fronts of impacts/heavy-landing
// as a motion reference, with stepped frost puffs in place of grit.
import { fit, Rng } from "../../core/index.js";

export const meta = {
  name: "Ice landing", desc: "Cold powder rolls outward along both sides of the landing board.",
  tags: ["ice", "dust", "impact"], size: [384, 96], origin: [192, 76],
  duration: 0.8, fps: 15, loop: false, bg: "none",
  options: { palette: ["#a0eeff", "#edffff"], seed: 73 },
};

export function draw(p, t, o) {
  const rng = new Rng(o.seed), colors = fit(o.palette, 2);
  for (let i = 0; i < 24; i++) {
    const delay = rng.range(0, i % 3 === 0 ? 0.16 : 0.06);
    const life = rng.range(0.4, 0.64);
    const u = (t - delay) / life;
    const start = rng.range(12, 88), travel = rng.range(25, 60);
    const lift = rng.range(4, 16), radius = rng.range(12, 23);
    if (u <= 0 || u >= 1) continue;
    const x = (i % 2 ? 1 : -1) * (start + travel * (1 - (1-u)**3));
    const y = -lift * u;
    // Flat, overlapping stair-step silhouettes on a three-pixel grid.
    const step = 3;
    const cx = Math.round(x / step) * step, cy = Math.round(y / step) * step;
    const rx = Math.max(2, Math.round(radius * (0.6 + u) / step));
    const ry = Math.max(1, Math.round(rx * 0.38));
    const opacity = Math.min(1, u * 12, (1 - u) * 2) * 0.8;
    const color = colors[i % 3 === 0 ? 1 : 0];
    for (let row = -ry; row <= ry; row++) {
      const span = rx - Math.round(rx * 0.48 * (row / ry) ** 2);
      for (let dy = 0; dy < step; dy++) {
        for (let dx = -span * step; dx < (span + 1) * step; dx++) {
          p.blend(cx + dx, cy + row * step + dy, color, opacity);
        }
      }
    }
  }
}
