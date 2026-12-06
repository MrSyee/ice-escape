// Both effects use the same stepped silhouette and a single bright facet.
import { fit } from "../../core/index.js";

const [edge, ice, glint] = fit(["#579ebc", "#b5e9f7", "#effdff"], 3);

export function drawIceChip(p, x, y, radius, angle, alpha) {
  const cs = Math.cos(angle), sn = Math.sin(angle);
  const reach = Math.ceil(radius * 1.5);
  const cx = Math.round(x), cy = Math.round(y);
  for (let dy = -reach; dy <= reach; dy++) {
    for (let dx = -reach; dx <= reach; dx++) {
      const along = dx * cs + dy * sn, across = dy * cs - dx * sn;
      const depth = radius - Math.abs(along) / 1.45 - Math.abs(across) / 0.82;
      if (depth <= 0) continue;
      const color = depth < 0.75 ? edge : (across < -0.35 ? glint : ice);
      p.blend(cx + dx, cy + dy, color, alpha);
    }
  }
}
