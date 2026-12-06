// PixelFX one-shot. Use the two outward dust fronts of impacts/heavy-landing
// as a motion reference, with feathered ice powder in place of grit.
import { fit, Rng } from "../../core/index.js";

export const meta = {
  name: "Ice landing", desc: "Low frost clouds roll out from a heavy landing.",
  tags: ["ice", "dust", "impact"], size: [384, 96], origin: [192, 76],
  duration: 0.8, fps: 30, loop: false, bg: "none",
  options: { palette: ["#aacbdb", "#f3fcff"], seed: 73 },
};

export function draw(p, t, o) {
  const rng = new Rng(o.seed), colors = fit(o.palette, 2);
  for (let i = 0; i < 44; i++) {
    const delay = rng.range(0, i % 3 === 0 ? 0.16 : 0.06);
    const life = rng.range(0.4, 0.64);
    const u = (t - delay) / life;
    const start = rng.range(3, 72), travel = rng.range(32, 84);
    const lift = rng.range(5, 30), radius = rng.range(9, 22);
    if (u <= 0 || u >= 1) continue;
    const x = (i % 2 ? 1 : -1) * (start + travel * (1 - (1-u)**3));
    const y = -lift * u;
    const rx = radius * (0.55 + u), ry = rx * (0.42 + u * 0.3);
    const opacity = Math.min(1, u * 10) * (1-u)**1.4 * 0.53;
    for (let dy = -Math.ceil(ry); dy <= ry; dy++) {
      for (let dx = -Math.ceil(rx); dx <= rx; dx++) {
        const d = (dx/rx)**2 + (dy/ry)**2;
        if (d < 1) p.blend(x+dx, y+dy, colors[i % 4 === 0 ? 0 : 1], opacity * (1-d)**1.4);
      }
    }
  }
}
