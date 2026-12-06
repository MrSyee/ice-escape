// Shared flat, softly rounded ice flake, drawn in local PixelFX coordinates.
import { fit } from "../../core/index.js";

const [rim, fill] = fit(["#7cbcd6", "#e1faff"], 2);

export function drawIceChip(p, x, y, radius, angle, alpha) {
  const cs = Math.cos(angle), sn = Math.sin(angle);
  const reach = Math.ceil(radius * 1.5 + 1);
  for (let dy = -reach; dy <= reach; dy++) {
    for (let dx = -reach; dx <= reach; dx++) {
      const along = dx * cs + dy * sn;
      const across = dy * cs - dx * sn;
      const depth = radius - Math.hypot(along / 1.32, across / 0.77)
        - 0.19 * Math.abs(along + across);
      if (depth <= -0.5) continue;
      p.blend(x + dx, y + dy, rim, alpha * Math.min(1, depth + 0.5));
      if (depth > 0.45) p.blend(x + dx, y + dy, fill, alpha * Math.min(1, depth - 0.45));
    }
  }
}
