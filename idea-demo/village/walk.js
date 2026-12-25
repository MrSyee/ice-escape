// Coordinates use the paintings' native pixels. Side paths start at a fork on the main trail.
const trails = [
  {
    image: 'snow',
    main: [
      [423, 1568],
      [358, 1520],
      [346, 1495],
      [384, 1440],
      [419, 1390],
      [526, 1343],
      [588, 1298],
      [591, 1252],
      [554, 1176],
      [464, 1104],
      [461, 1060],
      [509, 1010],
      [584, 964],
      [636, 935],
      [612, 878],
      [629, 836],
      [500, 825],
      [316, 778],
      [230, 745],
      [199, 711],
      [202, 675],
      [261, 635],
      [344, 602],
      [374, 566],
      [350, 539],
      [282, 506],
      [244, 481],
    ],
    branches: [
      [4, [332, 1364], [270, 1310]],
      [15, [702, 818], [710, 789]],
    ],
    // Hit bounds and name plaque centers, in logical screen pixels.
    signs: [
      [0, 428, 212, 184, 114, 445],
      [270, 158, 165, 211, 336, 163],
      [43, 65, 133, 153, 106, 79],
    ],
    friends: [
      [317, 599],
      [130, 388],
      [201, 207],
    ],
  },
  {
    image: 'port',
    main: [
      [375, 1560],
      [350, 1448],
      [316, 1354],
      [359, 1264],
      [433, 1100],
      [426, 1025],
      [369, 971],
      [244, 902],
      [200, 846],
      [207, 801],
      [268, 744],
      [391, 701],
      [456, 666],
      [450, 580],
      [501, 519],
      [569, 496],
      [694, 466],
      [737, 442],
      [758, 389],
    ],
    branches: [
      [4, [541, 1100], [616, 1080]],
      [10, [206, 725]],
    ],
    signs: [
      [246, 363, 193, 140, 337, 380],
      [0, 217, 182, 115, 100, 221],
      [330, 15, 104, 160, 352, 63],
    ],
    friends: [
      [344, 512],
      [68, 343],
      [306, 194],
    ],
  },
  {
    image: 'pass',
    main: [
      [483, 1561],
      [527, 1511],
      [489, 1462],
      [370, 1399],
      [355, 1352],
      [418, 1314],
      [550, 1265],
      [654, 1217],
      [663, 1183],
      [629, 1147],
      [579, 1106],
      [580, 1047],
      [615, 993],
      [747, 928],
      [799, 885],
      [797, 848],
      [751, 822],
      [686, 788],
      [552, 766],
      [394, 721],
      [335, 684],
      [345, 661],
      [403, 630],
      [404, 592],
      [371, 550],
      [277, 501],
      [273, 468],
      [306, 427],
      [362, 400],
      [446, 365],
    ],
    branches: [
      [5, [315, 1293], [285, 1275]],
      [17, [735, 772], [759, 723]],
    ],
    signs: [
      [0, 467, 163, 129, 92, 470],
      [301, 198, 135, 137, 356, 206],
      [131, 62, 143, 99, 202, 74],
    ],
    friends: [
      [48, 630],
      [273, 335],
      [275, 154],
    ],
  },
]
const ratio = 440 / 941
for (const trail of trails) {
  const img = new Image()
  img.src = trail.image + '.png'
  trail.art = img
  const nodes = []
  function extend(from, points) {
    for (const [x, y] of points) {
      const start = nodes[from]
      const steps = start ? Math.ceil(Math.hypot(x - start.x, y - start.y) / 6) : 1
      for (let i = 1; i <= steps; i++) {
        const u = i / steps
        nodes.push({
          x: start ? start.x + (x - start.x) * u : x,
          y: start ? start.y + (y - start.y) * u : y,
          parent: from,
        })
        from = nodes.length - 1
      }
    }
    return from
  }
  const main = []
  let last = -1
  for (const point of trail.main) {
    last = extend(last, [point])
    main.push(last)
  }
  trail.doors = trail.branches.map(([fork, ...points]) => extend(main[fork], points)).concat(last)
  trail.nodes = nodes
  trail.at = 0
}
let route = [],
  destination = -1,
  arrivedAt = 0,
  walkFrame = 0,
  lastTick = 0,
  walkingKey = -1
function stopWalk() {
  route = []
  destination = -1
  arrivedAt = 0
  walkingKey = -1
}
function walkTo(index) {
  const trail = trails[village],
    nodes = trail.nodes
  const ancestors = new Set()
  for (let i = trail.at; i >= 0; i = nodes[i].parent) ancestors.add(i)
  const down = []
  let fork = index
  while (!ancestors.has(fork)) {
    down.push(fork)
    fork = nodes[fork].parent
  }
  route = []
  for (let i = trail.at; i !== fork; i = nodes[i].parent) route.push(nodes[i].parent)
  route.push(...down.reverse())
  destination = trail.doors.indexOf(index)
  arrivedAt = 0
}
function walkNear(x, y) {
  const trail = trails[village]
  let nearest = -1,
    dist = 54
  trail.nodes.forEach((p, i) => {
    const d = Math.hypot(x - p.x * ratio, y - p.y * ratio)
    if (d < dist) {
      nearest = i
      dist = d
    }
  })
  if (nearest !== -1) walkTo(nearest)
}
function walkKey(d) {
  const trail = trails[village]
  if (d === 0 || d === 2) {
    walkingKey = d
    walkTo(d === 0 ? trail.doors[2] : 0)
  } else {
    const here = trail.nodes[trail.at]
    const door = trail.doors
      .filter((i) => (trail.nodes[i].x - here.x) * (d === 1 ? 1 : -1) > 0)
      .sort((a, b) => Math.abs(trail.nodes[a].y - here.y) - Math.abs(trail.nodes[b].y - here.y))[0]
    if (door != null) {
      walkingKey = -1
      walkTo(door)
    }
  }
}
function atmosphere() {
  c.save()
  for (let i = 0; i < 50; i++) {
    const f = time * 0.95 + i * 3.8
    if (village === 0) {
      oval(
        (73 * i + 18 * Math.sin(f) + 25) % 440,
        (83 * i + time * (13 + (i % 15))) % 785,
        0.9 + (i % 3) * 0.55,
        0.9 + (i % 3) * 0.55,
        '#ffffffbd',
      )
    } else if (village === 1) {
      const x = (i * 61) % 430,
        y = 123 + ((i * 43) % 556)
      if ((y < 200 && x < 229) || (x < 118 && y > 453 && y < 555) || (x > 265 && y > 256 && y < 357)) {
        c.globalAlpha = 0.36 + 0.32 * Math.sin(f * 2)
        oval(x + Math.sin(f) * 4, y, 3 + 1.7 * Math.cos(f), 0.8, '#ffeac0')
      }
    } else {
      c.globalAlpha = 0.48 + 0.42 * Math.cos(f)
      oval(
        10 + ((i * 83) % 420) + 5 * Math.cos(f),
        45 + ((i * 217) % 670) + 6 * Math.sin(f),
        1.6,
        1.6,
        '#ffed97',
      )
    }
  }
  c.restore()
}
function map() {
  const trail = trails[village],
    v = villages[village]
  const dt = Math.min(0.06, time - lastTick)
  lastTick = time
  c.drawImage(trail.art, 0, 0, 440, 1672 * ratio)
  atmosphere()
  const walking = route.length > 0
  if (walking) {
    walkFrame += dt * 15
    trail.progress = (trail.progress || 0) + dt * 81
    const n = Math.min(route.length, Math.floor(trail.progress))
    if (n) trail.at = route.splice(0, n).at(-1)
    trail.progress %= 1
  }
  const p = trail.nodes[trail.at],
    next = trail.nodes[route[0]]
  if (route.length) {
    c.setLineDash([1.8, 8])
    path(
      [p, ...route.map((i) => trail.nodes[i])].map((n) => [n.x * ratio, n.y * ratio]),
      null,
      '#713e26aa',
      3,
    )
    c.setLineDash([])
    const end = trail.nodes[route.at(-1)]
    oval(end.x * ratio, end.y * ratio, 8, 4, null, white, 2)
  }
  const count = v.places.filter(([name]) => best[name]).length
  trail.signs.forEach(([x, y, w, h, a, b], i) => {
    const name = v.places[i][0],
      done = best[name]
    if (done) bird(i + 1, ...trail.friends[i], 33)
    const active = i === destination
    const bg = active ? '#ffd278' : done ? '#285e56' : cream
    const label = (done ? '✓  ' : '') + name
    c.font = '16px Jua'
    const width = c.measureText(label).width + 27
    rect(a - width / 2, b - 14, width, 31, 12, '#152f4160')
    rect(a - width / 2, b - 16, width, 30, 12, bg, ink, 1.4)
    text(label, a, b - 1, 16, done && !active ? white : ink)
    const go = () => {
      walkingKey = -1
      walkTo(trail.doors[i])
    }
    hit(a - width / 2, b - 20, width, 40, go)
    hit(x, y, w, h, go)
  })
  const x = p.x * ratio,
    y = p.y * ratio,
    size = 35 + y * 0.027
  oval(x, y, size * 0.37, size * 0.092, '#372c3670')
  c.save()
  c.translate(x, y)
  c.rotate(walking ? Math.sin(walkFrame) * 0.12 : 0)
  const bob = walking ? Math.abs(Math.sin(walkFrame)) * 4 : Math.sin(time * 2) * 1.2
  bird(0, 0, -size * 0.45 - bob, size, next && next.y < p.y - 2 ? 2 : 0, next?.x < p.x)
  c.restore()
  rect(0, 778, 440, 62, 0, cream)
  villages.forEach((v, i) =>
    button(
      10 + 141 * i,
      786,
      136,
      41,
      v.name,
      () => {
        stopWalk()
        village = i
      },
      i === village ? ink : '#f1e7d1',
      i === village ? white : ink,
      17,
    ),
  )
  const status =
    destination >= 0
      ? v.places[destination][0] + (next ? ' 가는 길' : ' 도착')
      : walking
        ? '산책 중'
        : count === 3
          ? '친구들을 모두 만났어요'
          : '길이나 건물을 눌러 걸어가요'
  rect(107, 10, 226, 34, 17, '#15323dec')
  text(status + '   ·   ' + count + '/3', 220, 27, 15, cream)
  if (!next && destination >= 0) {
    if (!arrivedAt) arrivedAt = time
    if (time - arrivedAt > 0.32) {
      const i = destination
      stopWalk()
      buttons = []
      enter(i)
    }
  }
}
