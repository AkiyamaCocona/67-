extends RefCounted

## 大厅入场动画：底纸淡入、模式卡自右滑入、底部元素依次浮现。


static func play(
	host: Node,
	background: Control,
	title: Control,
	footer: Control,
	hint: Control,
	quick_bar: Control,
	quit_button: Control,
	cards: Array
) -> void:
	title.modulate.a = 0.0
	footer.modulate.a = 0.0
	hint.modulate.a = 0.0
	quick_bar.modulate.a = 0.0
	quit_button.modulate.a = 0.0
	for card in cards:
		card.modulate.a = 0.0
		card.position += Vector2(18.0, 0)

	var tween := host.create_tween().set_parallel(true)
	tween.tween_property(background, "modulate:a", 1.0, 0.55) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(title, "modulate:a", 1.0, 0.72) \
		.set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(footer, "modulate:a", 1.0, 0.55) \
		.set_delay(0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(hint, "modulate:a", 1.0, 0.55) \
		.set_delay(0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(quick_bar, "modulate:a", 1.0, 0.55) \
		.set_delay(0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(quit_button, "modulate:a", 1.0, 0.55) \
		.set_delay(0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in cards.size():
		var card: Control = cards[i]
		tween.tween_property(card, "modulate:a", 1.0, 0.55) \
			.set_delay(0.22 + i * 0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(card, "position:x", card.position.x - 18.0, 0.62) \
			.set_delay(0.22 + i * 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
