extends RefCounted

const Score := preload("res://game/challenge/challenge_score.gd")

static func fill(content: VBoxContainer, result: Dictionary, is_best := false) -> void:
	var total := RaceUI.box_horizontal(12)
	content.add_child(total)
	total.add_child(RaceUI.label("%d" % int(result["score"]), 54, RaceUI.AMBER, true))
	total.add_child(RaceUI.label("分", 18, RaceUI.SUBTLE))
	RaceUI.space(total, 1, true, true)
	total.add_child(RaceUI.label(str(result["grade"]), 52, RaceUI.ICE, true))
	var reason := Score.reason_label(result.get("reason", &""))
	var percent := Score.progress_percent(result)
	var finish_summary := "%s  ·  完成 %d%%" % [reason, percent]
	if is_best:
		finish_summary += "  ·  刷新个人最佳"
	content.add_child(RaceUI.label(finish_summary, 19, RaceUI.TEXT))
	RaceUI.line(content)
	var actual := Score.clock(int(result["elapsed_ms"]))
	var reference := Score.clock(int(result["reference_ms"]))
	_row(content, "时间分", "%d" % int(result["time_points"]))
	var times := "用时 %s   基准 %s" % [actual, reference]
	var reset_count := int(result["resets"])
	if reset_count > 0:
		times += "   罚时 +%d 秒" % reset_count
	content.add_child(RaceUI.label(times, 14, RaceUI.SUBTLE))
	_row(content, "奖牌   铜 %d×10   银 %d×20   金 %d×45" % [
		result["copper"], result["silver"], result["gold"]], "+%d" % int(result["medal_points"]))
	_row(content, "技巧环   %d / 4" % int(result["rings"]), "+%d" % int(result["ring_points"]))
	_row(content, "有效碰撞   %d 次" % int(result["impacts"]), "−%d" % int(result["impact_points"])
		if int(result["impact_points"]) > 0 else "0", RaceUI.HOT)
	if int(result["cap_reduction"]) > 0:
		_row(content, "完成度上限", "−%d" % int(result["cap_reduction"]), RaceUI.HOT)

static func _row(content: VBoxContainer, caption: String, amount: String, color := RaceUI.AMBER) -> void:
	var row := RaceUI.box_horizontal(6)
	content.add_child(row)
	row.add_child(RaceUI.label(caption, 16))
	RaceUI.space(row, 1, true, true)
	row.add_child(RaceUI.label(amount, 24, color, true))
