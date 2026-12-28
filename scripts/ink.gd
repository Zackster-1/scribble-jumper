class_name Ink
extends RefCounted
## Procedural "hand-drawn ink" drawing helpers.
## All game art is drawn with these at load time onto ImageTextures,
## giving every sprite a wobbly, sketchy, pen-on-paper look.

const INK := Color(0.13, 0.17, 0.22)       # dark pen ink
const PAPER := Color(0.985, 0.97, 0.92)


## Deterministic pseudo-random so art is stable between runs.
class Rng:
	var seed := 1234567
	func _init(s: int) -> void:
		seed = s
	func next() -> float:
		seed = int(posmod(seed * 1103515245 + 12345, 2147483648))
		return float(seed) / 2147483648.0
	func rangef(a: float, b: float) -> float:
		return lerpf(a, b, next())
	func rangef_range(a: float) -> float:
		return rangef(-a, a)


## Wobbly line between two points (split into jittered segments).
static func wobble_line(img: Image, a: Vector2, b: Vector2, color: Color, width: float, rng: Rng, amp := 1.2) -> void:
	var dist := a.distance_to(b)
	var steps := maxi(2, int(dist / 6.0))
	var prev := a
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var p := a.lerp(b, t)
		if i < steps:
			p += Vector2(rng.rangef_range(amp), rng.rangef_range(amp))
		_dot_disc(img, prev, p, color, width * 0.5, rng, amp * 0.35)
		prev = p


## Filled wobbly polygon outline pass: draws a jittered outline of a point list.
static func wobble_outline(img: Image, points: PackedVector2Array, color: Color, width: float, rng: Rng, amp := 1.4, closed := true) -> void:
	var count := points.size()
	if count < 2:
		return
	var last := count - 1 if closed else count - 2
	for i in range(count if closed else count - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % count]
		wobble_line(img, a, b, color, width, rng, amp)


## Thick round stroke: draws a disc at every position along the path.
static func _dot_disc(img: Image, from: Vector2, to: Vector2, color: Color, radius: float, rng: Rng, amp := 0.3) -> void:
	var dist := from.distance_to(to)
	var steps := maxi(1, int(dist / maxf(radius * 0.5, 0.8)))
	for i in range(steps + 1):
		var t := float(i) / maxi(steps, 1)
		var p := from.lerp(to, t) + Vector2(rng.rangef_range(amp), rng.rangef_range(amp))
		disc(img, p, radius * rng.rangef(0.86, 1.14), color, rng)


## Filled circle with a slightly irregular edge (ink blot).
static func disc(img: Image, center: Vector2, radius: float, color: Color, rng: Rng) -> void:
	var r2 := radius * radius
	var jit := rng.rangef(0.0, 0.12) * radius
	for y in range(int(maxf(0.0, center.y - radius - 1)), int(minf(img.get_height() - 1, center.y + radius + 1)) + 1):
		for x in range(int(maxf(0.0, center.x - radius - 1)), int(minf(img.get_width() - 1, center.x + radius + 1)) + 1):
			var d := Vector2(x - center.x, y - center.y)
			var edge := sqrt(d.x * d.x + d.y * d.y) + sin(atan2(d.y, d.x) * 5.0 + center.x) * jit * 0.5
			if edge <= radius:
				var alpha := 1.0
				if edge > radius - 1.0:
					alpha = clampf(radius - edge, 0.0, 1.0)
				img.set_pixel(x, y, Color(color.r, color.g, color.b, color.a * alpha))


## Fills a convex-ish polygon by scanlines, then caller can outline it.
static func fill_poly(img: Image, points: PackedVector2Array, color: Color) -> void:
	if points.size() < 3:
		return
	var min_y := INF
	var max_y := -INF
	for p in points:
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	for y in range(int(floor(min_y)), int(ceil(max_y)) + 1):
		if y < 0 or y >= img.get_height():
			continue
		var xs := PackedFloat32Array()
		var fy := float(y) + 0.5
		for i in range(points.size()):
			var a: Vector2 = points[i]
			var b: Vector2 = points[(i + 1) % points.size()]
			if (a.y <= fy and b.y > fy) or (b.y <= fy and a.y > fy):
				var t := (fy - a.y) / (b.y - a.y)
				xs.append(a.x + (b.x - a.x) * t)
		xs.sort()
		for i in range(0, xs.size() - 1, 2):
			for x in range(int(xs[i]), int(xs[i + 1]) + 1):
				if x >= 0 and x < img.get_width():
					img.set_pixel(x, y, color)


static func rounded_rect_points(size: Vector2, radius: float, segs := 4) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var half := size * 0.5
	var r := minf(radius, minf(half.x, half.y))
	var centers := [
		Vector2(half.x - r, -half.y + r),
		Vector2(half.x - r, half.y - r),
		Vector2(-half.x + r, half.y - r),
		Vector2(-half.x + r, -half.y + r),
	]
	var start_angles := [-PI * 0.5, 0.0, PI * 0.5, PI]
	for c in range(4):
		for i in range(segs + 1):
			var a: float = start_angles[c] + (PI * 0.5) * float(i) / segs
			pts.append(centers[c] + Vector2(cos(a), sin(a)) * r)
	return pts


static func offset_points(points: PackedVector2Array, offset: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p + offset)
	return out


static func ellipse_points(radius: Vector2, segs := 28, squash := 1.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(segs):
		var ang := TAU * float(i) / segs
		pts.append(Vector2(cos(ang) * radius.x, sin(ang) * radius.y * squash))
	return pts


## Finalize an image into a texture with mipmaps off and lossless compression.
static func to_texture(img: Image) -> ImageTexture:
	var tex := ImageTexture.create_from_image(img)
	return tex


static func new_img(w: int, h: int, fill := Color(0, 0, 0, 0)) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(fill)
	return img
