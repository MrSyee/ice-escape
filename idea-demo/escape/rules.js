const directions = [[1,0],[0,1],[-1,0],[0,-1]]
function glide(level, from, dir, used) {
  const path = []
  let pos = from
  for (;;) {
    const [dx,dy] = directions[dir]
    const next = pos + dx + 6*dy
    if (pos%6+dx<0 || pos%6+dx>5 || next<0 || next>=36 || level.rocks.includes(next)) break
    pos = next
    path.push(pos)
    if (pos !== level.special) continue
    if (level.kind === 0 && !used) break
    if (level.kind === 1) dir = 3-dir
    if (level.kind === 2) {
      path.push(level.spring)
      pos = level.spring
    }
  }
  return path
}

const levels = [
  {kind:0,start:7,special:25,rocks:[34,22,3,29,2],goal:28,par:2},
  {kind:0,start:16,special:13,rocks:[27,7,33,2,23,20],goal:26,par:4},
  {kind:1,start:9,special:7,rocks:[3,24,14,5,25],goal:0,par:3},
  {kind:1,start:7,special:25,rocks:[20,14,12,33,0,9],goal:29,par:5},
  {kind:2,start:21,special:27,rocks:[8,34,0,24,1],spring:16,goal:17,par:3},
  {kind:2,start:25,special:27,rocks:[2,20,1,35,19,14],spring:7,goal:12,par:5}
]
