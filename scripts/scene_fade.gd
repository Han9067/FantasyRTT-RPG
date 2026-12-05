extends CanvasLayer

signal finished
var curtain := ColorRect.new()

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	curtain.color = Color.BLACK
	add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func transition(change_scene: Callable) -> void:
	if visible: return
	show()
	curtain.modulate.a = 0
	var was_paused := get_tree().paused
	get_tree().paused = true
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(curtain, "modulate:a", 1.0, 0.18)
	tween.tween_callback(change_scene)
	tween.tween_property(curtain, "modulate:a", 0.0, 0.22)
	await tween.finished
	hide()
	get_tree().paused = was_paused
	finished.emit()

func _input(_event: InputEvent) -> void:
	if visible: get_viewport().set_input_as_handled()
