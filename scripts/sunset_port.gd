extends RefCounted

const Rounds := preload("res://scripts/original_rounds.gd")
const NAME := "노을 포구"
# Each pair has four clear landing tiles at both ends. The seal guards the first A.
const STAGES := [
	["첫 선착장", "조개 숨구멍을 지나 같은 방향으로 나와요.", [" .", "0A.  .", " .  .AG", "     ."]],
	["갈매기 여울", "물속을 건너 오른쪽 섬에 닿아요.", ["...", "0A.  ...", "...  .A.", "     ..G"]],
	["닻 모양 부두", "부두 끝에서 방향을 바꿔요.", [" .    G..", "0A.   .A.", " .    ...", "...   ..."]],
	["그물 창고", "친구를 움직여 멈출 자리를 만들어요.", ["...   .1G", ".A0   .A.", "...   ...", "...   ..."]],
	["물개 바위", "물개를 한 번 밀면 숨구멍이 열려요.", ["...", "0A.  ...", "...  .A.", "     ..G"], true],
	["산호 만", "물개가 비켜난 틈에 건너가요.", [" ...", " .A.  .", "..1. .A.", ".G   ...", "     ..0"], true],
	["쌍둥이 섬", "조개끼리, 불가사리끼리 이어져요.", [" .  .", "0A..A.", " .  .B.", "     .", "  .", " .B.", "  ..G"]],
	["어시장 골목", "두 물길을 거쳐 어시장으로 가요.", ["..1  ...", ".A.  .A.", ".G.  ...", "      .", "...  .B.", " .B.  .", "  0"]],
	["등대 아래", "열린 물길은 한 번 지나면 닫혀요.", [".1.   .", ".A.  .A.", "...  ...", "   . .B0", "  .B. .", "  .G."], true],
	["노을 등대", "친구와 마지막 등불을 켜요.", ["....  ...", "1A.2  .A.", "....  ...", "      GB.", "  .0. ...", "  .B.", "  ..."], true],
]


static func puzzle(index: int) -> Dictionary:
	var stage: Array = STAGES[index]
	return Rounds.build_shape({"rows": stage[2], "piece": 0, "guard": stage.size() > 3})
