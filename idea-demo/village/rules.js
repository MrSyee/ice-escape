// Directions and mirror bits match scripts/board.gd.
function trace(board, positions, piece, direction) {
  let cell = positions[piece]
  const path = [],
    turns = new Set()
  while (!(board.walls[cell] & (1 << direction))) {
    const next = cell + [-16, 1, 16, -1][direction]
    if (next !== positions[piece] && positions.includes(next)) break
    cell = next
    path.push(cell)
    const mirror = board.mirrors[cell]
    if (mirror == null || mirror >> 1 === piece) continue
    const key = cell * 4 + direction
    if (turns.has(key)) return []
    turns.add(key)
    direction ^= mirror & 1 ? 3 : 1
  }
  return cell === positions[piece] || cell in board.mirrors ? [] : path
}
