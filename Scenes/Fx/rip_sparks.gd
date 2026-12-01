class_name RipSparks
extends Node2D
## Glowing sparks that gather into one point, like a firework played backwards.
## Used when a death grants RiP: they appear around the fallen card and converge
## on the RiP counter. The node frees itself once every spark has arrived.

const COUNT := 10
## Start distance of the sparks from the fallen card, in pixels (min, max).
const SPREAD := Vector2(50, 130)
## Sideways bend of each spark's path, in pixels.
const CURVE := 90.0
## The latest a spark may leave, as a share of the duration.
const MAX_DELAY := 0.25
const TRAIL := 0.07

var _color: Color
var _target: Callable
var _destination: Vector2
var _sparks: Array[Dictionary] = []


## Spawns the sparks around `from` (global) flying into `to` (global). Returns the
## tween so callers can await the moment the last spark arrives.
static func spawn(
	parent: Node,
	from: Vector2,
	to: Vector2,
	color: Color,
	duration: float = 0.7,
	spread: Vector2 = SPREAD,
	target: Callable = Callable(),
) -> Tween:
	var burst := RipSparks.new()
	burst._color = color
	burst._target = target
	burst._destination = to
	burst.top_level = true
	parent.add_child(burst)
	burst.global_position = Vector2.ZERO

	var tween := burst.create_tween().set_parallel()
	for index in COUNT:
		var angle := TAU * index / COUNT + randf_range(-0.3, 0.3)
		var start := from + Vector2.from_angle(angle) * randf_range(spread.x, spread.y)
		var bend := (to - start).orthogonal().normalized() * randf_range(-CURVE, CURVE)
		burst._sparks.append({"start": start, "control": start.lerp(to, 0.5) + bend, "end": to})
		burst._sparks[index]["t"] = 0.0
		var delay := randf_range(0.0, MAX_DELAY) * duration
		(
			tween
			. tween_method(burst._move.bind(index), 0.0, 1.0, duration - delay)
			. set_delay(delay)
			. set_trans(Tween.TRANS_QUAD)
			. set_ease(Tween.EASE_IN)
		)
	tween.chain().tween_callback(burst.queue_free)
	return tween


func _move(progress: float, index: int) -> void:
	_sparks[index]["t"] = progress
	queue_redraw()


func _point(spark: Dictionary, progress: float) -> Vector2:
	var start: Vector2 = spark["start"]
	var control: Vector2 = spark["control"]
	var end: Vector2 = spark["end"]
	return start.lerp(control, progress).lerp(control.lerp(end, progress), progress)


func _draw() -> void:
	var drift: Vector2 = _target.call() - _destination if _target.is_valid() else Vector2.ZERO
	for spark in _sparks:
		var progress: float = spark["t"]
		if progress >= 1.0:
			continue
		var point := _point(spark, progress) + drift * progress
		var size := lerpf(1.0, 0.6, progress)
		if progress > 0.0:
			var tail_progress := maxf(0.0, progress - TRAIL)
			var tail := _point(spark, tail_progress) + drift * tail_progress
			draw_line(tail, point, Color(_color, 0.5), 3.5 * size)
		# Soft halo, bright body and a light core read as a glow on any background.
		draw_circle(point, 13.0 * size, Color(_color, 0.22))
		draw_circle(point, 7.0 * size, Color(_color, 0.6))
		draw_circle(point, 4.0 * size, _color)
		draw_circle(point, 2.0 * size, _color.lightened(0.6))
