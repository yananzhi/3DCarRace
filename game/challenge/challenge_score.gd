extends RefCounted

const CAR_ID := "yangwang_u9x"
const RULES_REVISION := 1
const PROGRESS_SCALE := 1_000_000
const START_NITRO := 1.50
const IMPACT_PENALTY := 40
const RESET_MS := 1000
const RING_POINTS := 30

const FINISHED := &"finished"
const TIMEOUT := &"timeout"
const WRECKED := &"wrecked"
const STOPPED := &"stopped"

static func reference_ms(course: TrackSpec) -> int:
	return maxi(1, roundi(course.challenge_reference_seconds * 1000.0))

static func limit_seconds(base_ms: int) -> int:
	@warning_ignore("integer_division")
	return (maxi(1, base_ms) * 17 + 9999) / 10000

static func history_key(course: TrackSpec) -> String:
	return "%s@%d/%s/r%d/%d" % [
		course.id, course.layout_revision, CAR_ID, RULES_REVISION, reference_ms(course)]

static func evaluate(base_ms: int, elapsed_ms: int, progress: int, copper: int,
		silver: int, gold: int, rings: int, impacts: int, resets: int, reason: StringName = &"") -> Dictionary:
	var reference := maxi(1, base_ms)
	var pace_ms := maxi(0, elapsed_ms) + resets * RESET_MS
	var p := clampi(progress, 0, PROGRESS_SCALE)
	var time_numerator := clampi(155 * reference * p - 100 * pace_ms * PROGRESS_SCALE,
		0, 65 * reference * p)
	@warning_ignore("integer_division")
	var time_points := 700 * time_numerator / (65 * reference * PROGRESS_SCALE)
	var medal_points := 10 * copper + 20 * silver + 45 * gold
	var ring_points := RING_POINTS * rings
	var subtotal := time_points + medal_points + ring_points
	@warning_ignore("integer_division")
	var cap := 1000 * p / PROGRESS_SCALE
	var cap_reduction := maxi(0, subtotal - cap)
	var impact_points := IMPACT_PENALTY * impacts
	var total := maxi(0, subtotal - cap_reduction - impact_points)
	return {
		"reason": reason, "progress": p, "elapsed_ms": elapsed_ms, "pace_ms": pace_ms,
		"reference_ms": reference, "resets": resets, "time_points": time_points,
		"copper": copper, "silver": silver, "gold": gold, "medal_points": medal_points,
		"rings": rings, "ring_points": ring_points, "impacts": impacts, "impact_points": impact_points,
		"cap_reduction": cap_reduction, "score": total, "grade": grade(total),
	}

static func grade(score: int) -> String:
	if score >= 900:
		return "S"
	if score >= 750:
		return "A"
	if score >= 600:
		return "B"
	if score >= 400:
		return "C"
	return "D"

static func better(candidate: Dictionary, previous: Dictionary) -> bool:
	if candidate.get("reason") != FINISHED:
		return false
	if previous.is_empty():
		return true
	for field: String in ["score", "pace_ms", "impacts", "rings", "medal_points"]:
		var next := int(candidate[field])
		var old := int(previous[field])
		if next != old:
			return next < old if field == "pace_ms" or field == "impacts" else next > old
	return false

static func progress_percent(result: Dictionary) -> int:
	@warning_ignore("integer_division")
	return int(result["progress"]) * 100 / PROGRESS_SCALE

static func clock(ms: int) -> String:
	@warning_ignore("integer_division")
	return "%02d:%02d.%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]

static func reason_label(reason: StringName) -> String:
	match reason:
		FINISHED: return "有效冲线"
		TIMEOUT: return "时间到"
		WRECKED: return "车辆撞毁"
		STOPPED: return "提前结束"
	return ""
