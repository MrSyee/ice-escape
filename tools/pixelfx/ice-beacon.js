// PixelFX 5294518: render ice/ice-beacon --sheet. Godot tints the white mask.
// holy/divine-shield inspired the glints travelling around the rim.
import { TAU, star, WHITE } from "../../core/index.js";

export const meta = {
  name: "Ice beacon", desc: "Paired tracking arcs with two orbiting ice glints.",
  tags: ["ice", "target"], size: [80, 80], origin: [40, 40],
  duration: 1.3, fps: 20, loop: false, bg: "dark", options: {},
};

export function draw(p, t) {
  const u = t / meta.duration;
  const alpha = Math.min(1, u * 9, (1 - u) * 5);
  if (alpha <= 0) return;
  const pulse = Math.cos(2 * TAU * u);
  const r = 23 + 2 * pulse;
  for (let i = 0; i < 4; i++) {
    const angle = TAU * (i / 4 + u / 4);
    p.arc(0, 0, r, 4, angle + 0.29, angle + 1.28, WHITE, alpha);
    if (i % 2 === 0) {
      const x = r * Math.cos(angle), y = r * Math.sin(angle);
      p.poly(star(x, y, 3, 7 - pulse, 4, 0), WHITE, alpha);
    }
  }
}
