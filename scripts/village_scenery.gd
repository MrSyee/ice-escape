extends RefCounted

# Silhouettes use the same illustration pixels as village_walk.gd. Their base
# determines when a penguin passes from behind the scenery to the front.
const BUILDINGS := [
	[
		[121,889, 172,853, 172,797, 204,793, 202,827, 243,807, 315,865, 367,901, 364,969, 318,969, 316,980, 131,980],
		[929,551, 988,534, 989,527, 990,465, 1045,390, 1090,461, 1091,526, 1096,539, 1146,558, 1144,601, 1096,609, 981,607, 931,593],
		[168,214, 180,182, 209,182, 209,154, 203,149, 246,65, 295,150, 288,158, 288,181, 330,200, 356,251, 353,287, 171,290]
	],
	[
		[847,881, 877,868, 877,844, 919,815, 974,817, 975,797, 1004,798, 1015,887, 1037,942, 994,954, 856,950],
		[117,454, 139,446, 140,420, 199,390, 257,421, 258,448, 279,465, 290,518, 119,527],
		[970,222, 980,109, 973,105, 976,72, 1004,35, 1038,74, 1037,108, 1032,111, 1036,147, 1066,147, 1091,182, 1084,219, 1007,234]
	],
	[
		[153,820, 183,785, 245,805, 305,780, 330,831, 305,837, 303,899, 313,920, 178,914, 172,854],
		[953,440, 985,447, 1035,405, 1079,449, 1115,446, 1106,503, 1092,512, 1104,583, 967,591, 976,510, 952,491],
		[524,143, 559,114, 573,55, 614,20, 652,31, 695,28, 700,72, 682,88, 696,117, 727,146, 716,188, 668,208, 577,205, 527,181]
	]
]
# Reuse trees from the same painting to break up the open areas.
const TREE_SHAPES := [
	[89,682, 96,700, 108,710, 103,713, 115,731, 108,731, 130,758, 118,757, 141,784, 125,789, 127,807, 100,803, 100,830, 80,830, 80,802, 62,811, 69,801, 62,795, 68,785, 58,785, 66,771, 56,760, 69,750, 74,733, 68,732, 79,713, 74,709],
	[960,545, 970,516, 949,508, 914,511, 912,501, 930,484, 964,487, 973,506, 970,480, 937,475, 934,465, 952,454, 967,459, 974,445, 1003,449, 1001,460, 1031,465, 1033,483, 1003,488, 981,504, 994,510, 1009,495, 1036,502, 1030,518, 989,515, 975,524, 977,546],
	[343,366, 340,345, 314,341, 312,329, 332,319, 340,306, 358,305, 375,317, 373,327, 386,338, 373,344, 352,344, 349,367]
]
const ROOTS := [Vector2(90,830), Vector2(969,546), Vector2(346,367)]
const GROVES := [
	[Vector2(451,934), Vector2(544,646), Vector2(716,540), Vector2(797,851), Vector2(392,545)],
	[Vector2(734,911), Vector2(536,481), Vector2(699,631)],
	[Vector2(565,960), Vector2(695,581), Vector2(486,532)]
]
const HUB := Vector2(1045,457)

var layers: Array[Dictionary] = []


func _init(region: int, art_size: Vector2) -> void:
	for i in 3:
		_add(BUILDINGS[region][i], art_size, Vector2.ZERO, region == 0 and i == 1)
	_add(TREE_SHAPES[region], art_size, Vector2.ZERO)
	if region == 1:
		_add([232,254, 264,232, 245,222, 276,195, 316,181, 378,222,
			353,238, 316,229, 293,272, 277,272, 282,249], art_size, Vector2.ZERO)
	elif region == 2:
		_add([260,500, 297,479, 306,452, 318,430, 332,454, 369,491,
			333,489, 325,536, 304,538, 311,505], art_size, Vector2.ZERO)
		_add([371,845, 411,810, 423,784, 462,823, 505,845, 457,853,
			451,884, 422,894, 419,852], art_size, Vector2.ZERO)
	for root: Vector2 in GROVES[region]:
		_add(TREE_SHAPES[region], art_size, root - ROOTS[region])


func _add(coords: Array, art_size: Vector2, offset: Vector2, mill := false) -> void:
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	var base := 0.0
	for i in range(0, coords.size(), 2):
		var point := Vector2(coords[i], coords[i+1])
		points.append(point + offset)
		uv.append(point / art_size)
		base = maxf(base, point.y + offset.y)
	layers.append({"y": base, "points": points, "uv": uv, "mill": mill})


# Cover the original four blade tips with nearby snow before drawing the village.
func clear_sails(canvas: CanvasItem, art: Texture2D) -> void:
	for tip in [
		[Vector2(968,406),Vector2(996,379),Vector2(1036,435),Vector2(1024,453)],
		[Vector2(1092,385),Vector2(1120,412),Vector2(1066,453),Vector2(1050,438)],
		[Vector2(964,503),Vector2(992,531),Vector2(1039,475),Vector2(1025,460)],
		[Vector2(1089,534),Vector2(1117,506),Vector2(1062,460),Vector2(1048,477)]
	]:
		var source := []
		for point: Vector2 in tip:
			source.append(point - Vector2(420, 0))
		_patch(canvas, art, tip, source)


func draw_mill(canvas: CanvasItem, art: Texture2D, angle: float) -> void:
	var wall := PackedVector2Array([Vector2(987,463),Vector2(1092,463),
		Vector2(1096,528),Vector2(984,528)])
	_patch(canvas, art, wall, [Vector2(1024,525),Vector2(1061,525),
		Vector2(1058,549),Vector2(1026,549)])
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(987,466),Vector2(1029,466),
		Vector2(992,528),Vector2(984,528)]), Color("#57304244"))
	canvas.draw_texture_rect_region(art, Rect2(1035,499,20,25), Rect2(1035,499,20,25))
	canvas.draw_line(Vector2(986, 466), Vector2(1094, 466), Color("#422d28"), 6)
	canvas.draw_line(Vector2(985, 472), Vector2(1095, 472), Color("#63394480"), 8)
	var roof := PackedVector2Array([Vector2(979,465), Vector2(1001,431),
		Vector2(1084,431), Vector2(1104,465)])
	_patch(canvas, art, roof, [Vector2(980,465), Vector2(992,448),
		Vector2(1092,448), Vector2(1102,465)])
	var cap := PackedVector2Array([Vector2(999,434), Vector2(1037,391),
		Vector2(1053,391), Vector2(1087,434)])
	_patch(canvas, art, cap, [Vector2(1031,425), Vector2(1037,391),
		Vector2(1053,391), Vector2(1055,428)])
	canvas.draw_line(Vector2(1034, 466), Vector2(1056, 466), Color("#704027"), 7)
	for i in 4:
		var axis := Vector2.from_angle(angle + i * PI * 0.5)
		var cross := axis.orthogonal()
		var corners := PackedVector2Array()
		for p in [Vector2(19,-7),Vector2(87,-15),Vector2(87,15),Vector2(19,7)]:
			corners.append(HUB + axis * p.x + cross * p.y)
		canvas.draw_line(HUB, HUB + axis * 23, Color("#794023"), 7, true)
		canvas.draw_line(HUB, HUB + axis * 23, Color("#ffc066"), 3, true)
		_patch(canvas, art, corners, [Vector2(1055,439), Vector2(1093,389),
			Vector2(1116,412), Vector2(1066,450)])
		corners.append(corners[0])
		canvas.draw_polyline(corners, Color("#89451c"), 2, true)
	canvas.draw_circle(HUB, 9, Color("#713219"), true, -1, true)
	canvas.draw_circle(HUB, 6, Color("#ffc554"), true, -1, true)
	canvas.draw_circle(HUB, 3, Color("#713219"), true, -1, true)


func _patch(canvas: CanvasItem, art: Texture2D, points: PackedVector2Array, source: Array) -> void:
	var uv := PackedVector2Array()
	for point: Vector2 in source:
		uv.append(point / art.get_size())
	canvas.draw_polygon(points, PackedColorArray([Color.WHITE]), uv, art)
