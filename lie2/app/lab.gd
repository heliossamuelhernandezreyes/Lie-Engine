extends Control

const World = preload("res://world.gd")
var world := World.new()
var view := SubViewport.new()
var frame := TextureRect.new()
var ready_for_input := false

func _ready() -> void:
    view.size = Vector2i(960,600)
    view.own_world_3d = true
    view.transparent_bg = true
    view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    add_child(view)
    view.add_child(world)
    if not world.initialize():
        var warning := Label.new()
        warning.text = world.bank.fault
        add_child(warning)
        return
    frame.texture = view.get_texture()
    frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    add_child(frame)
    frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),true)
    ready_for_input = true
