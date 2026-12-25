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
const styles = ['미니멀', '손그림', '소프트 2.5D']
const villages = [
  {
    name: '눈꽃 마을',
    board: 0,
    sky: '#b9e2ea',
    snow: '#eef7f6',
    hill: '#9bc2cf',
    pine: '#487e79',
    roof: '#ca543e',
    places: [
      ['빨간 우체국', 'post', 214, [0, 1, 2]],
      ['풍차 언덕', 'mill', 149, [7, 14, 13]],
      ['호숫가 시계탑', 'clock', 53, [0, 16, 1, 2, 3]],
    ],
  },
  {
    name: '노을 포구',
    board: 2,
    sky: '#ffdcba',
    snow: '#fff4e6',
    hill: '#cfaaa1',
    pine: '#506f69',
    roof: '#a64b3e',
    places: [
      ['바닷가 등대', 'light', 44, [4, 5, 6]],
      ['선착장 매표소', 'post', 220, [8, 13, 14, 15]],
      ['바람개비 언덕', 'mill', 53, [4, 13, 12, 8, 11]],
    ],
  },
  {
    name: '달빛 고개',
    board: 1,
    sky: '#495679',
    snow: '#e9eafa',
    hill: '#8791b4',
    pine: '#364462',
    roof: '#79649a',
    places: [
      ['별빛 시계탑', 'clock', 42, [0, 0, 1], 131],
      ['수정 풍차', 'mill', 73, [13, 13, 14], 112],
      ['산마루 우편소', 'post', 148, [11, 8, 12, 9, 10]],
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
  style = 2,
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
  style = save.style ?? 2
  sound = save.sound ?? true
} catch {}
function save() {
  try {
    localStorage.setItem('villageWalk', JSON.stringify({ best, style, sound }))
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
function tree(x, y, s) {
  const v = villages[village]
  c.save()
  c.translate(x, y)
  c.scale(s, s)
  oval(3, 1, 17, 4, '#39547722')
  rect(-3, -18, 6, 19, 2, '#846351')
  for (let i = 0; i < 3; i++) {
    const w = 19 - i * 3,
      b = -10 - i * 13
    path(
      [
        [-w, b],
        [0, b - 31],
        [w, b],
      ],
      v.pine,
    )
    path(
      [
        [-w + 3, b - 5],
        [0, b - 31],
        [w - 3, b - 5],
        [4, b - 10],
        [-4, b - 6],
      ],
      '#fffff8',
    )
  }
  c.restore()
}
function landmark(kind, x, y, s) {
  const v = villages[village],
    tower = kind === 'light' || kind === 'mill',
    r = v.roof
  c.save()
  c.translate(x, y)
  c.scale(s, s)
  oval(7, 1, 61, 10, '#2e587522')
  const w = tower ? 23 : 45,
    h = kind === 'clock' ? 77 : 54
  path(
    [
      [-w, 0],
      [-w + (tower ? 7 : 0), -h],
      [w - (tower ? 7 : 0), -h],
      [w, 0],
      [-w, 0],
    ],
    '#ffe7ba',
    ink,
    2,
  )
  if (kind === 'light') {
    rect(-21, -35, 42, 15, 0, r)
    rect(-17, -79, 34, 24, 2, '#ffce69', ink, 2)
    rect(-24, -59, 48, 6, 2, ink)
  } else if (!tower) {
    for (let i of [-1, 1]) {
      rect(i * 28 - 8, -34, 16, 19, 2, '#ffca67', ink, 2)
      path(
        [
          [i * 28, -33],
          [i * 28, -16],
        ],
        null,
        ink,
        1.5,
      )
    }
    rect(24, -h - 26, 10, 24, 1, '#a45841', ink, 2)
    for (let i = 0; i < 3; i++) {
      const f = (time * 0.26 + i / 3) % 1
      oval(29 + f * 12, -h - 30 - f * 40, 4 + f * 7, 4 + f * 6, '#ffffff75')
    }
  }
  const base = kind === 'light' ? -78 : -h
  path(
    [
      [-w - 8, base],
      [0, base - 30],
      [w + 8, base],
      [-w - 8, base],
    ],
    r,
    ink,
    2,
  )
  path(
    [
      [-w - 8, base - 4],
      [0, base - 34],
      [w + 8, base - 4],
    ],
    null,
    white,
    7,
  )
  rect(-10, -25, 20, 25, 5, '#386671', ink, 2)
  oval(5, -11, 1.8, 1.8, '#ffd56f')
  if (kind === 'post') {
    rect(-13, -54, 26, 17, 2, white, r, 2)
    path(
      [
        [-12, -53],
        [0, -44],
        [12, -53],
      ],
      null,
      r,
      2,
    )
    rect(-56, -15, 4, 16, 1, ink)
    rect(-64, -27, 20, 15, 4, coral, ink, 1.5)
  } else if (kind === 'clock') {
    oval(0, -56, 18, 18, cream, ink, 3)
    path(
      [
        [0, -67],
        [0, -56],
        [9, -53],
      ],
      null,
      ink,
      2.5,
    )
  } else if (kind === 'mill') {
    c.translate(0, -54)
    c.rotate(time * 0.36)
    for (let i = 0; i < 4; i++) {
      c.rotate(Math.PI / 2)
      rect(-2, -55, 11, 43, 2, cream, ink, 1.7)
      path(
        [
          [0, 0],
          [0, -54],
        ],
        null,
        ink,
        2,
      )
    }
    oval(0, 0, 6, 6, r, ink, 2)
  }
  c.restore()
}
function sky() {
  const v = villages[village]
  rect(0, 0, 440, 840, 0, v.snow)
  rect(0, 0, 440, 220, 0, grad(0, 220, v.sky, v.snow))
  oval(351, 92, 28, 28, '#fff3c6')
  if (village === 2) oval(341, 82, 23, 23, '#697498')
  for (let i = 0; i < 5; i++) {
    let x = ((i * 133 + time * 3) % 600) - 90,
      y = 100 + i * 14
    oval(x, y, 45, 6, '#ffffff80')
    oval(x + 8, y - 5, 19, 9, '#ffffff80')
  }
  for (let i = 0; i < 5; i++) {
    const x = i * 117 - 14,
      y = 116 + ((i * 43) % 48)
    path(
      [
        [x - 120, 230],
        [x, y],
        [x + 133, 230],
      ],
      v.hill,
    )
    path(
      [
        [x - 40, y + 38],
        [x, y],
        [x + 46, y + 39],
        [x + 16, y + 28],
        [x, y + 39],
        [x - 9, y + 25],
      ],
      white,
    )
  }
  oval(236, 253, 360, 69, v.snow)
  for (let i = 0; i < 23; i++) tree(i * 21, 218 + Math.sin(i * 0.6) * 8, 0.35 + (i % 4) * 0.09)
}
const spots = [
  [117, 603],
  [314, 437],
  [135, 291],
]
function map() {
  sky()
  const v = villages[village]
  oval(421, 631, 181, 149, v.hill)
  for (let i = 0; i < 14; i++) {
    const x = 274 + ((i * 37) % 160),
      y = 565 + ((i * 13) % 145)
    oval(x, y, 8 + (i % 8), 1.5, '#ffffff90')
  }
  for (const [x, y, s] of [
    [11, 408, 1.6],
    [55, 423, 1],
    [382, 316, 1.2],
    [414, 334, 1.7],
    [36, 566, 0.85],
    [217, 554, 0.82],
    [235, 565, 0.5],
    [34, 692, 1.5],
    [80, 710, 1],
    [399, 510, 0.8],
  ])
    tree(x, y, s)
  c.beginPath()
  c.moveTo(186, 780)
  c.bezierCurveTo(230, 692, 76, 697, 117, 603)
  c.bezierCurveTo(126, 487, 349, 554, 314, 437)
  c.bezierCurveTo(303, 363, 153, 453, 135, 291)
  c.strokeStyle = '#c7afa155'
  c.lineWidth = 33
  c.stroke()
  c.strokeStyle = cream
  c.lineWidth = 26
  c.stroke()
  c.setLineDash([1, 11])
  c.strokeStyle = '#b79073'
  c.lineWidth = 4
  c.stroke()
  c.setLineDash([])
  for (let i = 2; i >= 0; i--) {
    const [x, y] = spots[i],
      [name, type] = v.places[i]
    landmark(type, x, y, 0.98)
    const done = best[name]
    rect(x - 73, y + 10, 146, 39, 19, done ? '#437267' : cream, ink, 1.6)
    text((done ? '✓  ' : '') + name, x, y + 30, 18, done ? white : ink)
    hit(x - 75, y - 102, 150, 155, () => enter(i))
  }
  const count = v.places.filter(([name]) => best[name]).length
  bird(0, 189, 681 + Math.sin(time * 3) * 1.8, 57)
  for (let j = 0; j < count; j++) bird([2, 1, 3][j], 235 + 42 * j, 680 + Math.sin(time * 3 + j) * 2, 42)

  text('빙판 탈출   ·   마을 산책', 220, 36, 16, village === 2 ? white : ink)
  text(v.name, 220, 84, 38, village === 2 ? white : ink)
  button(17, 60, 47, 46, '‹', () => (village = (village + 2) % 3), cream, ink, 33)
  button(376, 60, 47, 46, '›', () => (village = (village + 1) % 3), cream, ink, 33)
  rect(0, 734, 440, 106, 0, cream)
  text(count === 3 ? '친구들이 모두 모였어요!' : '건물을 눌러 얼음판을 열어 보세요', 220, 759, 17)
  villages.forEach((v, i) =>
    button(
      13 + i * 140,
      781,
      134,
      40,
      v.name,
      () => (village = i),
      i === village ? ink : white,
      i === village ? white : ink,
      16,
    ),
  )
}
const spot = () => villages[village].places[place]
function enter(i) {
  place = i
  board = boards[villages[village].board]
  ;[, , goal, solution] = spot()
  target = board.targets[goal]
  positions = board.positions.slice()
  if (spot()[4] != null) positions[target] = spot()[4]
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
  if (style === 2) {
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
  } else if (style === 1) {
    path(
      [
        [x, y],
        [(x + a) / 2 + 0.8, (y + b) / 2 - 0.7],
        [a, b],
      ],
      null,
      '#465754',
      4,
    )
  } else path(pts, null, ink, 3)
}
function rink() {
  const hand = style === 1,
    soft = style === 2
  const y0 = 206.5
  if (soft) {
    rect(16, y0 + 10, 408, 418, 15, '#163b5025')
    rect(14, y0, 412, 419, 13, '#639bae')
    rect(14, y0 - 5, 412, 418, 13, '#b7dfe5')
  }
  rect(
    20,
    y0,
    400,
    400,
    7,
    soft ? grad(y0, 400, '#e5f8f8', '#bddfed') : hand ? '#faf3de' : '#faffff',
    ink,
    2,
  )
  // Each row spans sixteen cells.
  for (let i = 0; i < 16; i++) {
    for (let j = 0; j < 16; j++) {
      const x = 20 + i * 25,
        y = y0 + j * 25
      if ((i + j) % 2 === 0) rect(x, y, 25, 25, 0, hand ? '#c6965310' : '#63b7c416')
      if (soft && (i * 3 + j * 7) % 11 === 0)
        path(
          [
            [x + 6, y + 13],
            [x + 13, y + 6],
          ],
          null,
          '#ffffff88',
          2,
        )
    }
  }
  for (let i = 1; i < 16; i++) {
    const x = 20 + i * 25,
      y = y0 + i * 25
    for (let j = 0; j < 16; j++) {
      const a = hand ? Math.sin(i * 19 + j) * 0.8 : 0,
        b = hand ? Math.sin(i * 19 + j + 1) * 0.8 : 0
      const stroke = hand ? '#af966159' : '#4d96a74d'
      path(
        [
          [x + a, y0 + j * 25],
          [x + b, y0 + j * 25 + 25],
        ],
        null,
        stroke,
        0.8,
      )
      path(
        [
          [20 + j * 25, y + a],
          [45 + j * 25, y + b],
        ],
        null,
        stroke,
        0.8,
      )
    }
  }
  rect(195, 381.5, 50, 50, 4, hand ? '#e6d5ac' : '#6397aa')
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
    if (soft) oval(x + 1, y + 9, 10, 3, '#204b6638')
    const bounce = i === selected ? Math.max(0, 1 - (time - lastImpact) * 9) : 0
    bird(i, x, y - 1, 24 + Math.sin(bounce * Math.PI) * 1.4)
  })
}
function game() {
  const v = villages[village]
  sky()
  landmark(spot()[1], 350, 177, 0.63)
  rect(0, 174, 440, 47, 0, v.snow)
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
  const fg = village === 2 ? white : ink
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
  rect(14, 763, 412, 56, 28, '#24475314')
  styles.forEach((s, i) =>
    button(
      19 + i * 136,
      768,
      130,
      45,
      s,
      () => {
        style = i
        save()
      },
      style === i ? ink : v.snow,
      style === i ? white : ink,
      17,
    ),
  )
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
  if (place < 0 || motion || won) return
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
  if (place < 0 || won || e.repeat) return
  const d = ['ArrowUp', 'ArrowRight', 'ArrowDown', 'ArrowLeft'].indexOf(e.key)
  if (d >= 0) move(d)
  if (e.key === 'z') undo()
}
Promise.all([...sprites.flat().map((img) => img.decode()), document.fonts.load('20px Jua')]).then(() =>
  requestAnimationFrame(frame),
)
