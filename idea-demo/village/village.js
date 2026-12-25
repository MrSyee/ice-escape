const canvas = document.querySelector('canvas'),
  c = canvas.getContext('2d')
c.scale(3, 3)
c.textBaseline = 'middle'
c.textAlign = 'center'
c.lineCap = c.lineJoin = 'round'
const ink = '#244753',
  cream = '#fff9e9',
  white = '#fff',
  coral = '#df5942'
const colors = ['#d74251', '#19825c', '#2669b2', '#be7815', '#263e47']
const symbols = ['♥', '♣', '♠', '♦']
const ice = new Image()
ice.src = '../../assets/backgrounds/ice-surface.png'
const villages = [
  {
    name: '눈꽃 마을',
    board: 0,
    snow: '#eef7f6',
    places: [
      ['빨간 우체국', 214, [0, 1, 2]],
      ['풍차 언덕', 149, [7, 14, 13]],
      ['숲속 시계탑', 53, [0, 16, 1, 2, 3]],
    ],
  },
  {
    name: '노을 포구',
    board: 2,
    snow: '#fff4e6',
    places: [
      ['돛단배 창고', 44, [4, 5, 6]],
      ['새벽 어시장', 220, [8, 13, 14, 15]],
      ['노을 등대', 53, [4, 13, 12, 8, 11]],
    ],
  },
  {
    name: '달빛 고개',
    board: 1,
    snow: '#e9eafa',
    places: [
      ['산길 찻집', 42, [0, 0, 1], 131],
      ['구름 종각', 73, [13, 13, 14], 112],
      ['별빛 천문대', 148, [11, 8, 12, 9, 10]],
    ],
  },
]
const sprites = ['red', 'green', 'blue', 'yellow', 'black'].map((name) =>
  ['', '-side', '-up'].map((suffix) => {
    const image = new Image()
    image.src = '../../assets/characters/penguin-' + name + suffix + '.png'
    return image
  }),
)
let village = 0,
  place = -1,
  best = {},
  sound = true,
  time = 0,
  buttons = [],
  press,
  audio
let board,
  goal,
  target,
  solution,
  positions,
  selected,
  moves,
  motion,
  won,
  hint,
  lastImpact = -1,
  drag = -1
try {
  const save = JSON.parse(localStorage.getItem('villageWalk') || '{}')
  best = save.best || {}
  sound = save.sound ?? true
} catch {}
function save() {
  try {
    localStorage.setItem('villageWalk', JSON.stringify({ best, sound }))
  } catch {}
}
function path(points, fill, stroke, width = 1) {
  c.beginPath()
  points.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)))
  paint(fill, stroke, width)
}
function paint(fill, stroke, width) {
  if (fill) {
    c.fillStyle = fill
    c.fill()
  }
  if (stroke) {
    c.strokeStyle = stroke
    c.lineWidth = width
    c.stroke()
  }
}
function rect(x, y, w, h, r, fill, stroke, width = 1) {
  c.beginPath()
  c.roundRect(x, y, w, h, r)
  paint(fill, stroke, width)
}
function oval(x, y, w, h, fill, stroke, width = 1) {
  c.beginPath()
  c.ellipse(x, y, w, h, 0, 0, Math.PI * 2)
  paint(fill, stroke, width)
}
function text(s, x, y, size, color = ink) {
  c.font = size + 'px Jua,sans-serif'
  c.fillStyle = color
  c.fillText(s, x, y + 1)
}
function grad(y, h, a, b) {
  const g = c.createLinearGradient(0, y, 0, y + h)
  g.addColorStop(0, a)
  g.addColorStop(1, b)
  return g
}
function hit(x, y, w, h, run) {
  buttons.push({ x, y, w, h, run })
}
function button(x, y, w, h, title, run, fill = cream, color = ink, size = 18) {
  rect(x, y + 3, w, h, h / 2, '#213e4928')
  rect(x, y, w, h, h / 2, fill)
  text(title, x + w / 2, y + h / 2, size, color)
  hit(x, y, w, h, run)
}
function bird(i, x, y, size, pose = 0, flip = false) {
  c.save()
  c.translate(x, y)
  if (flip) c.scale(-1, 1)
  c.drawImage(sprites[i][pose], -size / 2, -size / 2, size, size)
  c.restore()
}
const spot = () => villages[village].places[place]
function enter(i) {
  place = i
  board = boards[villages[village].board]
  ;[, goal, solution] = spot()
  target = board.targets[goal]
  positions = board.positions.slice()
  if (spot()[3] != null) positions[target] = spot()[3]
  selected = target
  moves = []
  won = 0
  motion = null
  hint = ''
}
function note(hz, duration, volume, delay = 0) {
  if (!sound || !audio) return
  const start = audio.currentTime + delay,
    o = audio.createOscillator(),
    g = audio.createGain()
  o.frequency.value = hz
  g.gain.setValueAtTime(0, start)
  g.gain.linearRampToValueAtTime(volume, start + 0.008)
  g.gain.exponentialRampToValueAtTime(0.00001, start + duration)
  o.connect(g)
  g.connect(audio.destination)
  o.start(start)
  o.stop(start + duration)
}
function move(d) {
  if (motion || won) return
  const path = trace(board, positions, selected, d)
  if (!path.length) return
  hint = ''
  moves.push({ piece: selected, from: positions[selected], code: selected * 4 + d })
  motion = { path: [positions[selected], ...path], start: time, duration: 0.11 + 0.024 * path.length }
}
function undo() {
  if (!moves.length) return
  const last = moves.pop()
  positions[last.piece] = last.from
  selected = last.piece
  motion = null
  hint = ''
  won = 0
}
function showHint() {
  if (motion) return
  const index = moves.findIndex((m, i) => solution[i] !== m.code)
  if (index >= 0) {
    hint = '되돌리기 ' + (moves.length - index) + '번이면 추천 경로로 돌아와요'
    return
  }
  const code = solution[moves.length]
  selected = code >> 2
  hint =
    '선택한 펭귄을 ' +
    ['위', '오른쪽', '아래', '왼쪽'][code % 4] +
    (code % 2 ? '으로' : '로') +
    ' 밀어 보세요'
}
const center = (p) => [32.5 + (p % 16) * 25, 219 + Math.floor(p / 16) * 25]
function movingBird() {
  const m = motion,
    n = m.path.length - 1,
    f = Math.min(1, (time - m.start) / m.duration)
  if (f >= 1) {
    positions[selected] = m.path[n]
    motion = null
    lastImpact = time
    if (positions[target] === goal) {
      won = time
      best[spot()[0]] = Math.min(best[spot()[0]] ?? Infinity, moves.length)
      save()
      note(784, 0.26, 0.035)
      note(1046, 0.32, 0.028, 0.105)
    } else note(940, 0.065, 0.011)
    return
  }
  const progress = f * f * (3 - 2 * f) * n,
    i = Math.floor(progress),
    u = progress - i
  const [x, y] = center(m.path[i]),
    [a, b] = center(m.path[i + 1])
  const px = x + (a - x) * u,
    py = y + (b - y) * u
  path([...m.path.slice(0, i + 1).map(center), [px, py]], '#0000', '#ffffffb0', 3.5)
  bird(selected, px, py, 26, a !== x ? 1 : b < y ? 2 : 0, a < x)
}
function wall(x, y, a, b) {
  const pts = [
    [x, y],
    [a, b],
  ]

  path(
    [
      [x, y + 2],
      [a, b + 2],
    ],
    null,
    '#32586570',
    5,
  )
  path(pts, null, '#295768', 4.8)
  path(
    [
      [x, y - 1],
      [a, b - 1],
    ],
    null,
    '#f6ffff',
    1.7,
  )
}
function rink() {
  const [light, dark, edge] = [
    ['#ecfcff', '#b9dded', '#53849e'],
    ['#fff1cd', '#a6dfda', '#337d83'],
    ['#eeedff', '#bcc2eb', '#525582'],
  ][village]
  const y0 = 206.5
  rect(16, y0 + 10, 408, 418, 15, '#163b5025')
  rect(14, y0, 412, 419, 13, edge)
  rect(14, y0 - 5, 412, 418, 13, dark)
  rect(20, y0, 400, 400, 7, grad(y0, 400, light, dark), ink, 2)
  c.save()
  c.globalAlpha = 0.26
  c.drawImage(ice, 20, y0, 400, 400)
  c.restore()
  for (let i = 1; i < 16; i++) {
    const x = 20 + i * 25,
      y = y0 + i * 25
    path(
      [
        [x, y0],
        [x, y0 + 400],
      ],
      null,
      '#28516c50',
      0.9,
    )
    path(
      [
        [20, y],
        [420, y],
      ],
      null,
      '#28516c50',
      0.9,
    )
  }
  rect(195, 381.5, 50, 50, 4, edge)
  text('❄', 220, 406, 30, white)
  board.walls.forEach((bits, p) => {
    const [cx, cy] = center(p),
      x = cx - 12.5,
      y = cy - 12.5
    if (bits & 1 && p >= 16 && p !== 135 && p !== 136) wall(x, y, x + 25, y)
    if (bits & 8 && p % 16 && p !== 120 && p !== 136) wall(x, y, x, y + 25)
  })
  for (const [p, m] of Object.entries(board.mirrors)) {
    const [x, y] = center(+p),
      s = m & 1 ? 8 : -8
    path(
      [
        [x - 8, y - s],
        [x + 8, y + s],
      ],
      null,
      colors[m >> 1],
      6,
    )
    path(
      [
        [x - 8, y - s],
        [x + 8, y + s],
      ],
      null,
      white,
      1.2,
    )
  }
  const [x, y] = center(goal)
  oval(x, y, 11, 11, colors[target], white, 1.4)
  text(symbols[target], x, y, 15, white)
  if (!motion && !won) {
    for (let d = 0; d < 4; d++) {
      const route = trace(board, positions, selected, d)
      if (!route.length || (drag >= 0 && drag !== d)) continue
      c.setLineDash(drag === d ? [] : [3, 5])
      path([positions[selected], ...route].map(center), null, colors[selected], 2)
      c.setLineDash([])
      if (route.at(-1) !== goal) oval(...center(route.at(-1)), 4.5, 4.5, white, colors[selected], 2)
    }
  }
  if (motion) movingBird()
  positions.forEach((p, i) => {
    if (motion && i === selected) return
    const [x, y] = center(p)
    if (i === selected && !won) oval(x, y, 13, 13, '#ffffffe5', colors[i], 1.5)
    oval(x + 1, y + 9, 10, 3, '#204b6638')
    const bounce = i === selected ? Math.max(0, 1 - (time - lastImpact) * 9) : 0
    bird(i, x, y - 1, 24 + Math.sin(bounce * Math.PI) * 1.4)
  })
}
function game() {
  const v = villages[village]
  const trail = trails[village]
  const [, y, , h] = trail.signs[place]
  const cropY = Math.max(0, y + h / 2 - 94)
  rect(0, 0, 440, 840, 0, v.snow)
  c.drawImage(trail.art, 0, cropY / ratio, 941, 209 / ratio, 0, 0, 440, 209)
  rect(0, 0, 440, 209, 0, grad(0, 209, '#112636cb', '#12354811'))
  button(14, 18, 82, 39, '‹  마을', () => {
    place = -1
    motion = null
  })
  button(
    338,
    18,
    88,
    39,
    sound ? '소리 켬' : '소리 끔',
    () => {
      sound = !sound
      save()
    },
    cream,
    ink,
    16,
  )
  const fg = white
  text(v.name, 220, 35, 17, fg)
  text(spot()[0], 220, 77, 31, fg)
  rect(15, 123, 255, 47, 23, cream)
  bird(target, 40, 145, 36)
  text(symbols[target], 70, 146, 20, colors[target])
  text('이동 ' + moves.length + '수   ·   최단 ' + solution.length + '수', 171, 146, 17)
  rink()
  text(
    hint ||
      (village === 2
        ? '같은 색 거울은 직진하고 다른 색은 꺾여요'
        : '펭귄을 고르고 점선을 누르거나 밀어 보세요'),
    220,
    653,
    17,
  )
  button(18, 682, 130, 47, '되돌리기', undo, white)
  button(155, 682, 130, 47, '길잡이', showHint, ink, white)
  button(292, 682, 130, 47, '처음부터', () => enter(place), white)

  for (let i = 0; i < 5; i++) {
    const x = 60 + i * 80
    oval(
      x,
      783,
      31,
      31,
      i === selected ? cream : '#ffffff94',
      i === selected ? colors[i] : '#24475328',
      i === selected ? 3 : 1,
    )
    bird(i, x, 782, i === selected ? 52 : 44)
    hit(x - 35, 746, 70, 74, () => {
      if (!motion) {
        selected = i
        hint = ''
      }
    })
  }
  if (won) {
    buttons = []
    if (time - won < 0.35) return
    rect(0, 0, 440, 840, 0, '#142d3966')
    rect(49, 259, 342, 307, 30, cream)
    bird(target, 220, 270, 75)
    text(spot()[0], 220, 342, 27)
    text(
      moves.length === solution.length ? '최단 경로로 도착했어요!' : '무사히 도착했어요!',
      220,
      382,
      19,
      coral,
    )
    text('이동 ' + moves.length + '수   ·   내 기록 ' + best[spot()[0]] + '수', 220, 417, 17)
    button(72, 454, 296, 47, '마을로 돌아가기', () => (place = -1), ink, white)
    button(72, 511, 296, 38, '다시 풀기', () => enter(place), white)
  }
}
function frame(ms) {
  time = ms / 1000
  buttons = []
  if (place < 0) map()
  else game()
  requestAnimationFrame(frame)
}
function coords(e) {
  const r = canvas.getBoundingClientRect()
  return [((e.clientX - r.left) * 440) / r.width, ((e.clientY - r.top) * 840) / r.height]
}
function direction(e) {
  const [x, y] = coords(e),
    dx = x - press.x,
    dy = y - press.y
  if (Math.hypot(dx, dy) < 13) return -1
  return Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 1 : 3) : dy > 0 ? 2 : 0
}
canvas.onpointerdown = (e) => {
  if (press) return
  if (window.AudioContext && sound) {
    audio ??= new AudioContext()
    audio.resume()
  }
  canvas.setPointerCapture(e.pointerId)
  const [x, y] = coords(e)
  const btn = buttons.find((b) => x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h)
  press = { x, y, id: e.pointerId, btn }
  if (btn || place < 0 || motion || won) return
  const i = positions.findIndex((p) => {
    const [a, b] = center(p)
    return Math.abs(x - a) <= 12.5 && Math.abs(y - b) <= 12.5
  })
  if (i >= 0) {
    selected = i
    hint = ''
    press.picked = true
  }
}
canvas.onpointermove = (e) => {
  if (press?.id === e.pointerId && !press.btn) drag = direction(e)
}
canvas.onpointercancel = () => {
  press = null
  drag = -1
}
canvas.onpointerup = (e) => {
  if (press?.id !== e.pointerId) return
  const { x, y, btn, picked } = press,
    d = direction(e)
  press = null
  drag = -1
  if (btn) {
    if (d === -1) btn.run()
    return
  }
  if (place < 0) {
    if (d === -1) walkNear(x, y)
    return
  }
  if (motion || won) return
  if (d !== -1) return move(d)
  if (picked) return
  for (let i = 0; i < 4; i++) {
    if (
      trace(board, positions, selected, i).some((p) => {
        const [a, b] = center(p)
        return Math.abs(x - a) <= 12.5 && Math.abs(y - b) <= 12.5
      })
    )
      return move(i)
  }
}
window.onkeydown = (e) => {
  if (e.repeat) return
  const d = ['ArrowUp', 'ArrowRight', 'ArrowDown', 'ArrowLeft'].indexOf(e.key)
  if (place < 0) {
    if (d >= 0) walkKey(d)
    if (e.key === 'Enter') {
      const trail = trails[village]
      if (trail.doors.includes(trail.at)) walkTo(trail.at)
    }
    return
  }
  if (won) return
  if (d >= 0) move(d)
  if (e.key === 'z') undo()
}
window.onkeyup = (e) => {
  if (place < 0 && walkingKey >= 0 && e.key === ['ArrowUp', '', 'ArrowDown'][walkingKey]) {
    if (route.length) stopWalk()
    else walkingKey = -1
  }
}
Promise.all([
  ice.decode(),
  ...trails.map((t) => t.art.decode()),
  ...sprites.flat().map((img) => img.decode()),
  document.fonts.load('20px Jua'),
]).then(() => requestAnimationFrame(frame))
