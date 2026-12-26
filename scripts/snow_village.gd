extends RefCounted

const Board := preload("res://scripts/board.gd")
const Solver := preload("res://scripts/solver.gd")
const NAME := "눈꽃 마을"
const BACKGROUND := preload("res://assets/backgrounds/play-ice-lake.png")
# Place, story, [goal cell, penguin] pairs, sky tint, island, starting cells and walls.
const STAGES := [
	["빨간 우체국", "시계탑에서 온 편지를 찾아요.", [[174, 0], [81, 2], [178, 1]], "#fff0bf38",
		Rect2i(6, 6, 4, 4), [94, 124, 8, 238, 50],
		[9, 22, 41, 74, 85, 133, 178, 186, 194, 233, 234, 241, 245, 269, 270, 321, 326, 361, 366, 382, 502, 561, 578, 621, 622, 693, 698, 709, 714, 722, 746, 785, 805, 818, 837, 838, 858, 881, 894, 917, 973, 1009]],
	["눈꽃 골목", "시계가 멈춰서 아침 종이 울리지 않아요.", [[165, 3], [60, 0], [17, 2]], "#ffe5ae29",
		Rect2i(7, 6, 2, 4), [174, 202, 228, 240, 194],
		[21, 53, 65, 70, 109, 110, 130, 145, 146, 190, 206, 237, 242, 250, 269, 278, 298, 313, 337, 357, 578, 598, 654, 657, 685, 686, 702, 717, 758, 797, 802, 821, 857, 858, 870, 901, 906, 929, 937, 942, 981, 1009]],
	["얼음 다리", "다리를 건너 시계공을 찾아가요.", [[84, 2], [225, 1], [179, 0]], "#ddfaff32",
		Rect2i(7, 6, 2, 4), [106, 137, 102, 165, 133],
		[13, 45, 85, 86, 101, 102, 157, 158, 170, 218, 233, 237, 242, 258, 261, 266, 274, 277, 318, 337, 378, 437, 617, 622, 642, 654, 693, 694, 713, 730, 758, 793, 814, 821, 845, 846, 873, 894, 897, 902, 969, 1013]],
	["솔방울 숲", "눈 위에 작은 발자국이 이어져요.", [[74, 3], [83, 1], [77, 0]], "#c7f5ff36",
		Rect2i(6, 6, 3, 3), [28, 238, 252, 86, 142],
		[6, 13, 41, 69, 86, 110, 145, 173, 190, 197, 198, 246, 258, 293, 298, 305, 329, 334, 441, 442, 458, 521, 530, 593, 602, 642, 661, 678, 713, 714, 737, 806, 817, 818, 833, 838, 869, 894, 945, 950, 977, 997]],
	["풍차 언덕", "풍차 뒤에서 초록 펭귄을 만났어요.", [[44, 1], [21, 0], [46, 3]], "#fff3ba38",
		Rect2i(7, 6, 2, 4), [91, 215, 193, 17, 157],
		[9, 37, 70, 81, 86, 114, 122, 133, 177, 181, 194, 206, 217, 218, 221, 226, 254, 265, 305, 310, 361, 362, 558, 621, 629, 634, 649, 650, 658, 717, 766, 805, 806, 818, 834, 842, 845, 850, 877, 905, 977, 1001]],
	["바람 쉼터", "바람이 잦아든 곳으로 친구를 보내요.", [[26, 3], [201, 0], [222, 2]], "#ffdcb43d",
		Rect2i(7, 6, 2, 2), [63, 253, 1, 155, 216],
		[9, 42, 45, 82, 89, 90, 105, 130, 145, 214, 249, 250, 273, 318, 325, 330, 361, 366, 374, 433, 498, 557, 578, 602, 633, 634, 665, 690, 705, 710, 742, 749, 766, 782, 805, 841, 885, 890, 921, 922, 973, 997]],
	["고드름 길", "친구와 힘을 합쳐 태엽을 찾아요.", [[206, 2], [108, 3], [43, 0]], "#ffcbaf48",
		Rect2i(6, 6, 3, 3), [161, 56, 189, 32, 218],
		[21, 53, 73, 74, 110, 134, 150, 166, 169, 197, 209, 229, 241, 246, 258, 285, 286, 333, 338, 382, 433, 434, 558, 578, 617, 638, 650, 657, 658, 693, 694, 709, 746, 809, 821, 826, 846, 849, 854, 909, 981, 1013]],
	["별빛 호수", "호수 건너편에 열쇠가 반짝여요.", [[28, 2], [20, 1], [75, 0]], "#bb9ae752",
		Rect2i(6, 6, 4, 4), [242, 36, 219, 186, 29],
		[5, 50, 53, 81, 82, 105, 106, 113, 129, 134, 150, 190, 213, 258, 266, 297, 302, 310, 325, 369, 462, 525, 558, 594, 617, 630, 638, 642, 653, 693, 713, 714, 730, 793, 801, 806, 889, 890, 897, 902, 981, 1013]],
	["전나무 언덕", "전나무를 지나 시계탑으로 올라가요.", [[91, 1], [200, 0], [222, 3]], "#736dc568",
		Rect2i(6, 6, 2, 4), [162, 234, 172, 78, 32],
		[21, 41, 58, 66, 121, 137, 138, 150, 169, 170, 182, 190, 209, 241, 257, 262, 270, 333, 361, 366, 498, 561, 609, 614, 653, 658, 709, 710, 722, 738, 766, 778, 785, 801, 826, 834, 837, 885, 945, 946, 973, 997]],
	["눈꽃 시계탑", "친구들과 함께 아침 종을 울려요.", [[116, 2], [227, 0], [22, 1]], "#5556ae76",
		Rect2i(7, 6, 3, 3), [179, 231, 150, 77, 106],
		[9, 41, 70, 85, 90, 117, 122, 133, 150, 169, 170, 182, 209, 245, 265, 266, 302, 322, 361, 382, 461, 466, 593, 594, 602, 638, 642, 665, 753, 758, 769, 774, 818, 846, 870, 877, 889, 890, 905, 933, 981, 1005]],
]


static func make_board(index: int) -> Board:
	var stage: Array = STAGES[index]
	var board := Board.new([], stage[4])
	for edge: int in stage[6]:
		board.add_wall(edge >> 2, edge & 3)
	for target in stage[2]:
		board.targets[target[0]] = target[1]
	return board


static func puzzle(index: int, part: int, board: Board, positions: PackedInt32Array) -> Dictionary:
	var target: Array = STAGES[index][2][part]
	var goal: int = target[0]
	var piece: int = target[1]
	var solver := Solver.new()
	var result := {}
	if not positions.has(goal):
		result = solver.solve(board, positions, goal, piece, 18000)
	# A detour can leave the planned exit occupied or too costly to solve.
	if result.get("status") != "solved":
		for cell in board.walls.size():
			if board.walls[cell] not in [3, 6, 9, 12] or positions.has(cell) or board.targets.has(cell):
				continue
			result = solver.solve(board, positions, cell, piece, 2400)
			if result.status == "solved":
				goal = cell
				break
	# Even if every corner search hits its budget, a legal slide gives a solvable exit.
	if result.get("status") != "solved":
		for action in positions.size() * 4:
			var cell := board.stop(positions, action >> 2, action % 4)
			if cell >= 0:
				piece = action >> 2
				goal = cell
				result = solver.solve(board, positions, goal, piece)
				break
	result.goal_cell = goal
	result.goal_piece = piece
	return {"board": board, "positions": positions.duplicate(), "puzzle": result, "new": part == 0}
