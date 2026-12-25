extends RefCounted

const Rounds := preload("res://scripts/original_rounds.gd")
const NAME := "눈꽃 마을"
const BACKGROUND := preload("res://assets/backgrounds/play-ice-lake.png")
const FLAKE := {"rows": ["  . .", " ....G", "  ..1", "..0....", "  ...", " .....", "  . ."], "piece": 0}
const FIR := {"rows": ["   .", "  2..", " .....", "   1", " .....", "....G..", "  0.."], "piece": 0}
const TOWER := {"rows": ["  1..", "  ...", "  G..", "  ...", " .2...", " ....0", "......."], "piece": 0}
# Place, story, board shape and light over the lake. The solver supplies par.
const STAGES := [
	["빨간 우체국", "시계탑에서 온 편지를 찾아요.", Rounds.ROUNDS[0], "#fff0bf38"],
	["눈꽃 골목", "시계가 멈춰서 아침 종이 울리지 않아요.", Rounds.ROUNDS[1], "#ffe5ae29"],
	["얼음 다리", "다리를 건너 시계공을 찾아가요.", Rounds.ROUNDS[2], "#ddfaff32"],
	["솔방울 숲", "눈 위에 작은 발자국이 이어져요.", Rounds.ROUNDS[4], "#c7f5ff36"],
	["풍차 언덕", "풍차 뒤에서 초록 펭귄을 만났어요.", Rounds.ROUNDS[6], "#fff3ba38"],
	["바람 쉼터", "초록 펭귄을 바람이 잦아든 곳으로 보내요.", Rounds.ROUNDS[7], "#ffdcb43d"],
	["고드름 길", "친구와 힘을 합쳐 태엽을 찾아요.", Rounds.ROUNDS[8], "#ffcbaf48"],
	["별빛 호수", "호수 건너편에 열쇠가 반짝여요.", FLAKE, "#bb9ae752"],
	["전나무 언덕", "전나무를 지나 시계탑으로 올라가요.", FIR, "#736dc568"],
	["눈꽃 시계탑", "세 친구와 함께 아침 종을 울려요.", TOWER, "#5556ae76"],
]


static func puzzle(index: int) -> Dictionary:
	return Rounds.build_shape(STAGES[index][2])
