extends Label

func show_points(amount: int) -> void:
	label_settings = label_settings.duplicate()
	text = str(amount)
	if amount < 0:
		label_settings.font_color = Color.html("b13e53")
		label_settings.outline_color = Color.html("5d275d")
	var tween = create_tween()
	tween.tween_property(self, "position:y", position.y - 20, 0.8)
	tween.parallel().tween_property(self, "modulate:a", 0.0, 0.8)
	tween.finished.connect(queue_free)

func show_text(word: String) -> void:
	label_settings = label_settings.duplicate()
	label_settings.font_color = Color.html("f4f4f4")
	label_settings.outline_color = Color.html("73eff7")
	text = word
	var tween = create_tween()
	tween.tween_property(self, "position:y", position.y - 20, 0.8)
	tween.parallel().tween_property(self, "modulate:a", 0.0, 0.8)
	tween.finished.connect(queue_free)
