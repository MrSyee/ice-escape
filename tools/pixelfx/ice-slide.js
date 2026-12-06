// Copy to src/fx/ice/ice-slide.js in PixelFX 5294518; run node tools/render.mjs ice/ice-slide --sheet.
import { cycle, TAU } from "../../core/index.js";

import { drawIceChip } from "./_ice-chip.js";

export const meta = {
  name: "Ice slide",
  desc: "Small chips peel off the ice and tumble behind a sliding penguin.",
  tags: ["ice", "debris", "directional", "loop"],
  size: [80, 40],
  origin: [68, 20],
  duration: 0.6,
  loop: true,
  fps: 20,
  bg: "light",
  options: { palette: ["#407c99", "#70b3cd", "#b9e9f5", "#f7fdff"], seed: 17 },
};

// Follow the crystal wake timing of ice/ice-lance, with a shorter pool
// of flat chips drawn for a penguin-sized ice tile.
export function draw(p, t, o) {
  cycle(t, meta.duration, 15, o.seed, (rng) => rng.range(0.28, 0.45), (age, life, rng) => {
    const progress = age / life;
    const x = rng.range(-5, 1) - rng.range(31, 62) * (1 - (1 - progress) ** 1.4);
    const y = rng.sign() * (rng.range(3, 8) + rng.range(8, 14) * progress);
    const radius = rng.range(3.0, 5.0) * (1 - progress * 0.5);
    const angle = rng.range(0, TAU) + rng.range(-2, 2) * age;
    const alpha = Math.min(1, progress * 14) * (1 - progress ** 3);
    drawIceChip(p, x, y, radius, angle, alpha);
  });
}
