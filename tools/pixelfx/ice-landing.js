// PixelFX one-shot. Use the two outward dust fronts of impacts/heavy-landing
// as a motion reference, with feathered ice powder in place of grit.
import { fit, Rng } from "../../core/index.js";

import { drawIceChip } from "./_ice-chip.js";

export const meta = {
  name: "Ice landing", desc: "Cold powder rolls outward as small ice splinters skip up from the impact.",
  tags: ["ice", "dust", "impact"], size: [384, 96], origin: [192, 76],
  duration: 0.8, fps: 15, loop: false, bg: "none",
  options: { palette: ["#a0eeff", "#edffff"], seed: 73 },
};

export function draw(p, t, o) {
  const rng = new Rng(o.seed), colors = fit(o.palette, 2);
  for (let i = 0; i < 44; i++) {
    const delay = rng.range(0, i % 3 === 0 ? 0.16 : 0.06);
    const life = rng.range(0.4, 0.64);
    const u = (t - delay) / life;
    const start = rng.range(12, 88), travel = rng.range(25, 60);
    const lift = rng.range(5, 30), radius = rng.range(14, 29);
    if (u <= 0 || u >= 1) continue;
    const x = (i % 2 ? 1 : -1) * (start + travel * (1 - (1-u)**3));
    const y = -lift * u;
    const rx = radius * (0.55 + u), ry = rx * (0.42 + u * 0.3);
    const opacity = Math.min(1, u * 10) * (1-u)**1.4 * 0.65;
    for (let dy = -Math.ceil(ry); dy <= ry; dy++) {
      for (let dx = -Math.ceil(rx); dx <= rx; dx++) {
        const d = (dx/rx)**2 + (dy/ry)**2;
        if (d < 1) p.blend(x+dx, y+dy, colors[i % 3 === 0 ? 1 : 0], opacity * (1-d)**1.4);
      }
    }
  }

  // A separate seeded stream keeps each shard on the same arc across frames.
  const shards = new Rng(o.seed + 1);
  for (let i = 0; i < 13; i++) {
    const age = t - shards.range(0, 0.09);
    const life = shards.range(0.32, 0.58);
    const start = shards.range(5, 78), distance = shards.range(20, 84);
    const height = shards.range(8, 24), radius = shards.range(2.1, 4.2);
    const spin = shards.range(-0.8, 0.8), phase = shards.range(0, Math.PI);
    const u = age / life;
    if (u <= 0 || u >= 1) continue;
    const x = (i % 2 ? -1 : 1) * (start + distance * u);
    const y = -4 * height * u * (1 - u);
    drawIceChip(p, x, y, radius, phase + spin * u, Math.min(1, u * 16, (1 - u) * 6));
  }
}
