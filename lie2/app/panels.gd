extends Control

const INK := Color("#0b161e")
const PANEL := Color("#11232e")
const CHIP := Color("#203743")
const WHITE := Color("#eef5f5")
const MUTED := Color("#a4bfc9")
const MINT := Color("#90ebcd")
const AMBER := Color("#ffae7c")
const SIDE := 384.0
var lab
var rail := Panel.new()
var progress := Label.new()
var fps := Label.new()
var tris := Label.new()
var pixel := Label.new()
var angle := Label.new()
var detail := Label.new()
var lamp := HSlider.new()
var buttons := []
var dialog := AcceptDialog.new()
var save_dialog := FileDialog.new()
var zip_dialog := AcceptDialog.new()
var zip_picker := FileDialog.new()
var share_button:Button
var folder_button:Button
var stage := Control.new()
var references := OptionButton.new()
var header := HBoxContainer.new()
var choices := HBoxContainer.new()
var foot := HBoxContainer.new()
var file_name := "Lie-Engine-2.7.json"

func panel_style(bg: Color, r: int=9, border: Color=Color.TRANSPARENT) -> StyleBoxFlat:
    var box := StyleBoxFlat.new()
    box.bg_color = bg
    box.set_corner_radius_all(r)
    box.border_color = border
    box.set_border_width_all(1)
    return box

func put(parent: Node, obj: Control, x: float, y: float, w: float, h: float) -> void:
    parent.add_child(obj)
    obj.position=Vector2(x,y)
    obj.size=Vector2(w,h)

func format_label(item: Label, title: String, font: int, color: Color) -> Label:
    item.text = title
    item.add_theme_color_override("font_color",color)
    item.add_theme_font_size_override("font_size",font)
    item.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
    item.mouse_filter=MOUSE_FILTER_IGNORE
    return item

func label(title: String, font: int, color: Color, x: int, y: int, w: int, h: int=28) -> void:
    put(rail,format_label(Label.new(),title,font,color),x,y,w,h)

func action(title: String, op: String, value, x: int, y: int, w: int, h: int=48) -> void:
    var btn := Button.new()
    btn.text=title
    btn.focus_mode=FOCUS_NONE
    btn.add_theme_font_size_override("font_size",16 if op=="mode" else 17)
    btn.add_theme_stylebox_override("disabled",panel_style(Color("#182c36")))
    btn.add_theme_color_override("font_disabled_color",Color("#607985"))
    btn.set_meta("choice",value)
    btn.pressed.connect(func(): lab.command("stop" if op in ["bundle","compare"] and lab.busy else op,btn.get_meta("choice")))
    if op in ["route","endurance"]:
        btn.custom_minimum_size=Vector2(w,h)
        choices.add_child(btn)
    else:
        put(rail,btn,x,y,w,h)
    buttons.append([btn,op,value])

func paint(btn: Button, accent: Color) -> void:
    var ink := INK if accent!=CHIP else WHITE
    btn.add_theme_stylebox_override("normal",panel_style(accent))
    btn.add_theme_stylebox_override("hover",panel_style(accent.lightened(0.1)))
    btn.add_theme_stylebox_override("pressed",panel_style(accent.darkened(0.14)))
    for state in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]:
        btn.add_theme_color_override(state,ink)

# AcceptDialog reapplies its theme to the button row as it opens.
# Keep padding in the style, so the active touch area survives relayout.
func paint_dialog(btn:Button,accent:Color) -> void:
    paint(btn,accent)
    for state in ["normal","hover","pressed"]:
        var box:=btn.get_theme_stylebox(state)
        box.content_margin_top=14
        box.content_margin_bottom=14
        box.content_margin_left=18
        box.content_margin_right=18

func setup(controller, frame: TextureRect) -> void:
    lab=controller
    set_anchors_and_offsets_preset(PRESET_FULL_RECT)
    var base := ColorRect.new()
    base.color=INK
    add_child(base)
    base.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
    add_child(stage)
    var behind := TextureRect.new()
    var glow := GradientTexture2D.new()
    glow.gradient = Gradient.new()
    glow.gradient.colors = PackedColorArray([Color("#345060"),Color("#172a36"),Color("#10202b")])
    glow.gradient.offsets = PackedFloat32Array([0,0.66,1])
    glow.fill = GradientTexture2D.FILL_RADIAL
    glow.fill_from = Vector2(0.50,0.43)
    glow.fill_to = Vector2(1.05,1.02)
    glow.width=512
    glow.height=320
    behind.texture=glow
    behind.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    stage.add_child(behind)
    behind.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
    stage.add_child(frame)
    frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
    frame.mouse_filter=MOUSE_FILTER_IGNORE
    add_child(header)
    header.add_theme_constant_override("separation",16)
    var mark := TextureRect.new()
    mark.texture=preload("res://icon.svg")
    mark.custom_minimum_size=Vector2(48,48)
    mark.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    mark.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    header.add_child(mark)
    header.add_child(format_label(Label.new(),"Lie Engine 2.7",27,WHITE))
    header.add_child(format_label(Label.new(),"LAB  08",15,AMBER))
    references.custom_minimum_size=Vector2(165,44)
    references.add_theme_font_size_override("font_size",16)
    references.add_theme_stylebox_override("normal",panel_style(CHIP))
    references.focus_mode=FOCUS_NONE
    references.add_item("Más pruebas")
    for id in lab.METHODS:
        references.add_item("Ver "+lab.Bench.TITLES[id])
    references.add_item("Combinar modos")
    references.add_item("Medir las 4")
    references.add_item("Meta 60 FPS")
    references.item_selected.connect(more)
    header.add_child(references)
    header.add_spacer(false)
    header.add_child(format_label(pixel,"",17,MUTED))
    header.add_child(format_label(fps,"",21,MINT))
    add_child(choices)
    choices.alignment=BoxContainer.ALIGNMENT_CENTER
    choices.add_theme_constant_override("separation",10)
    choices.add_child(format_label(Label.new(),"CÁMARA   ",15,MUTED))
    for i in lab.Routes.IDS.size():
        action(lab.Routes.LABELS[i],"route",lab.Routes.IDS[i],0,0,125,46)
    action("Test 15 min","endurance",0,0,0,132,46)
    add_child(foot)
    foot.add_theme_constant_override("separation",16)
    foot.add_child(format_label(tris,"",17,WHITE))
    foot.add_spacer(false)
    foot.add_child(format_label(detail,"",16,MUTED))
    add_child(rail)
    rail.add_theme_stylebox_override("panel",panel_style(PANEL,15))
    label("ESCENA",15,MUTED,18,12,230)
    for i in 4:
        action(["Ladrillo  ·  1","Muro  ·  200","Edificio  ·  1 000","Distrito  ·  10 000"][i],
            "scene",i,18+178*(i%2),46+55*(i/2),170)
    label("AJUSTES DEL MOTOR",15,MUTED,18,155,320)
    action("Paredes","toggle",1,18,185,170,45)
    action("Sombra simple","toggle",2,196,185,170,45)
    action("Relieve","toggle",4,18,236,104,45)
    action("Auto","variant",0,128,236,86,45)
    action("LOD píxel","variant",11,220,236,146,45)
    label("RESOLUCIÓN   /   ANCHO EN PÍXELES",15,MUTED,18,286,320)
    for i in 3:
        action(str(lab.WIDTHS[i]),"resolution",lab.WIDTHS[i],18+79*i,317,73)
    action("Pantalla","fit",0,255,317,111)
    label("DIRECCIÓN DE LA LUZ",15,MUTED,18,373,250)
    put(rail,format_label(angle,"",18,AMBER),282,373,82,28)
    angle.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
    lamp.min_value=-180
    lamp.max_value=180
    lamp.step=1
    lamp.add_theme_stylebox_override("slider",panel_style(CHIP,4))
    lamp.get_theme_stylebox("slider").content_margin_top=4
    lamp.get_theme_stylebox("slider").content_margin_bottom=4
    for t in ["grabber_area","grabber_area_highlight"]:
        lamp.add_theme_stylebox_override(t,panel_style(AMBER,4))
    lamp.value_changed.connect(func(v): lab.command("light",v))
    put(rail,lamp,22,403,340,49)
    action("Giro continuo","spin",0,18,453,170)
    action("Centrar","reset",0,196,453,170)
    var line := ColorRect.new()
    line.color=CHIP
    put(rail,line,18,513,348,1)
    put(rail,format_label(progress,lab.hint(),16,MUTED),18,517,348,29)
    progress.clip_text=true
    action("Prueba + ZIP","bundle",0,18,548,170,50)
    action("Último ZIP","archive",0,196,548,170,50)
    action("Comparar A/B","compare",0,18,607,170,50)
    action("Resultados","results",0,196,607,170,50)
    dialog.title="Lie Engine 2.7   /   Resultados"
    dialog.ok_button_text="Cerrar"
    var save := dialog.add_button("Guardar JSON",true,"save")
    var copy := dialog.add_button("Guardar ZIP",true,"zip")
    var short := dialog.add_button("Copiar resumen",true,"summary")
    for btn in [dialog.get_ok_button(),save,copy,short]:
        btn.custom_minimum_size=Vector2(140,46)
        paint_dialog(btn,MINT if btn==copy else CHIP)
    dialog.custom_action.connect(on_result)
    dialog.get_label().add_theme_font_size_override("font_size",16)
    dialog.get_label().add_theme_color_override("font_color",WHITE)
    var backdrop := panel_style(PANEL,8)
    backdrop.set_content_margin_all(14)
    dialog.add_theme_stylebox_override("panel",backdrop)
    add_child(dialog)
    save_dialog.title="Guardar medición"
    save_dialog.access=FileDialog.ACCESS_FILESYSTEM
    save_dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE
    save_dialog.filters=PackedStringArray(["*.json ; JSON"])
    save_dialog.use_native_dialog=true
    save_dialog.file_selected.connect(write_result)
    add_child(save_dialog)
    zip_dialog.title="Lie Engine 2.7   /   Archivo de pruebas"
    zip_dialog.ok_button_text="Cerrar"
    folder_button=zip_dialog.add_button("Guardar en…",true,"choose")
    share_button=zip_dialog.add_button("Compartir ZIP",true,"share")
    for btn in [zip_dialog.get_ok_button(),folder_button,share_button]:
        btn.custom_minimum_size=Vector2(152,50)
        paint_dialog(btn,MINT if btn==share_button else CHIP)
    zip_dialog.get_label().add_theme_font_size_override("font_size",18)
    zip_dialog.get_label().add_theme_color_override("font_color",WHITE)
    zip_dialog.add_theme_stylebox_override("panel",backdrop)
    zip_dialog.custom_action.connect(zip_action)
    add_child(zip_dialog)
    zip_picker.access=FileDialog.ACCESS_FILESYSTEM
    zip_picker.title="Guardar ZIP"
    zip_picker.file_mode=FileDialog.FILE_MODE_SAVE_FILE
    zip_picker.filters=PackedStringArray(["*.zip ; ZIP"])
    zip_picker.use_native_dialog=true
    zip_picker.file_selected.connect(write_zip)
    add_child(zip_picker)
    resized.connect(arrange)
    arrange()

func arrange() -> void:
    var left := size.x-SIDE-56
    var height := minf(left/1.6,size.y-190.0)
    var width := height*1.6
    stage.position=Vector2(24+(left-width)*0.5,70+(size.y-190.0-height)*0.5)
    stage.size=Vector2(width,height)
    header.position=Vector2(24,14)
    header.size=Vector2(left,50)
    choices.position=Vector2(24,size.y-110)
    choices.size=Vector2(left,46)
    foot.position=Vector2(24,size.y-57)
    foot.size=Vector2(left,42)
    rail.position=Vector2(size.x-SIDE-16,(size.y-682)*0.5)
    rail.size=Vector2(SIDE,682)

func sync() -> void:
    var w=lab.world
    references.disabled=lab.busy
    references.set_item_text(lab.METHODS.size()+3,"Salir de Meta 60" if lab.adaptive else "Meta 60 FPS")
    references.set_item_disabled(lab.METHODS.find("source")+1,w.scenario!=0)
    references.set_item_disabled(lab.METHODS.size()+2,lab.route in ["fixed","macro","edge"])
    references.select(0 if w.mode in ["auto","wall"] else lab.METHODS.find(w.mode)+1)
    for item in buttons:
        var b: Button=item[0]
        var op: String=item[1]
        var v=item[2]
        if op=="route" and v=="macro":
            v="edge" if w.scenario==1 else "macro"
            b.text="Canto" if v=="edge" else "Macro"
        b.set_meta("choice",v)
        var active: bool = ((op=="scene" and w.scenario==v) or (op=="toggle" and (w.mask() & v)!=0) or (op=="variant" and w.mode in ["auto","wall"] and w.mask()==v) or
            (op=="route" and lab.route==v) or (op=="fit" and lab.fit_screen) or (op=="resolution" and not lab.fit_screen and lab.view.size.x==v) or (op=="spin" and lab.spinning))
        b.disabled=(op=="endurance" and not w.pixel_lod) or (op=="variant" and v==11 and w.scenario==0) or (op=="all" and lab.route in ["fixed","macro","edge"]) or (lab.busy and op!="compare") or (op=="toggle" and v==1 and w.scenario==0) or (op=="results" and lab.latest.is_empty()) or (op=="route" and v=="macro" and w.scenario!=0)
        if op=="compare":
            b.disabled=lab.bundling
            b.text="Detener" if lab.busy and not lab.bundling else ("Probar LOD" if w.pixel_lod else "Comparar A/B")
        if op=="archive":
            b.disabled=lab.archive.is_empty() or lab.busy or lab.downloads.pending
        if op=="bundle":
            b.disabled=(lab.busy and not lab.bundling) or lab.downloads.pending
            b.text="Detener" if lab.bundling else "Prueba + ZIP"
        if op=="matrix":
            b.text="Combinar 4" if w.scenario==0 else "Combinar 8"
        paint(b,AMBER if op=="bundle" or (op=="compare" and lab.busy and not lab.bundling) else (MINT if active else CHIP))
    lamp.editable=not lab.busy
    lamp.set_value_no_signal(w.light_angle)
    angle.text="%d°" % roundi(w.light_angle)
    telemetry()

func telemetry() -> void:
    fps.text="Midiendo" if lab.busy else ("%d FPS" % Engine.get_frames_per_second() if Time.get_ticks_msec()>1200 and Engine.get_frames_per_second()>1 else "— FPS")
    pixel.text=("Meta 60  ·  %d × %d" if lab.adaptive and not lab.busy else "Render %d × %d") % [lab.view.size.x,lab.view.size.y]
    var n: int = lab.world.groups.size()
    tris.text="%d triángulos lógicos  ·  %d %s" % [lab.world.triangles,n,"grupo" if n==1 else "grupos"]
    detail.text="Arrastra para girar  ·  Dos dedos para acercar y mover" if OS.has_feature("mobile") else "Arrastra para girar  ·  Rueda para acercar"
    if lab.route=="edge":
        detail.text="Vista lateral del extremo del muro"
    if lab.route=="macro":
        detail.text="Primer plano del ladrillo"
    if lab.route=="fixed":
        detail.text="Se medirá el encuadre actual"
    if lab.world.pixel_lod:
        var tiers:PackedInt32Array=lab.world.shadow_lods
        tris.text="Sombras   ·   %d pieza   /   %d fila   /   %d fachada" % [tiers[0],tiers[1],tiers[2]]
        detail.text="Pantalla %d × %d   ·   Visor %d × %d   ·   LOD %d px" % [lab.display_info.screen[0],lab.display_info.screen[1],lab.display_info.image[0],lab.display_info.image[1],lab.display_info.effective_height]
    if lab.world.use_sectors and not lab.busy:
        tris.text="Sombras  ·  %d de 40 muros  ·  %d triángulos" % [lab.world.coverage.active,lab.world.coverage.triangles]
    if lab.busy:
        detail.text="Prueba %d de 6 · La luz se prueba con y sin sombras" % lab.trial_number if lab.bundling else "Midiendo tiempos por cuadro"
        tris.text="%d piezas" % lab.World.COUNTS[lab.world.scenario] if lab.world.scenario>0 else "1 pieza"

func present(result: Dictionary) -> void:
    file_name="Lie-Engine-2.7-"+("continuo-" if result.plan=="endurance" else "")+result.route+"-"+str(result.date_local).replace(":","-")+".json"
    dialog.dialog_text=lab.Bench.describe(result)
    dialog.popup_centered()

func on_result(id: StringName) -> void:
    if id=="summary":
        DisplayServer.clipboard_set(lab.Bench.describe(lab.latest))
        progress.text="Resumen copiado"
        dialog.hide()
    elif id=="zip":
        dialog.hide()
        lab.export_individual()
    elif id=="save":
        dialog.hide()
        save_dialog.current_file=file_name
        save_dialog.popup_file_dialog()

func write_result(path: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    if not file:
        progress.text="No se guardó. Usa Guardar ZIP."
        return
    file.store_string(JSON.stringify(lab.latest,"  "))
    file.flush()
    progress.text="JSON guardado" if file.get_error()==OK else "Error al guardar. Usa Guardar ZIP."
    file.close()

func more(i:int) -> void:
    if i>0 and i<=lab.METHODS.size():
        lab.command("mode",lab.METHODS[i-1])
    elif i==lab.METHODS.size()+3:
        lab.command("adaptive")
    elif i>lab.METHODS.size():
        lab.command("matrix" if i==lab.METHODS.size()+1 else "all")
    else:
        sync()

func present_zip(message:String="") -> void:
    var info:Dictionary=lab.archive
    var published:bool=not info.uri.is_empty()
    var caption:="6 de 6 recorridos completos" if info.kind=="auto" else "Prueba individual completa"
    var lines:=PackedStringArray([caption,""])
    if published:
        lines.append("Guardado en Descargas")
        lines.append(str(info.public_name).left(62))
        lines.append("")
        lines.append("Adjunta el ZIP completo sin descomprimirlo.")
    else:
        lines.append("Copia lista en la aplicación")
        lines.append(info.name)
        lines.append("")
        lines.append("Pulsa Guardar en… y selecciona Descargas.")
    if not message.is_empty():
        lines.append(message)
    lines.append("Incluye modelo, GPU y mediciones de la prueba.")
    zip_dialog.dialog_text="\n".join(lines)
    share_button.visible=published
    paint_dialog(folder_button,CHIP if published else MINT)
    zip_dialog.popup_centered(Vector2i(590,315))

func zip_action(id:StringName) -> void:
    zip_dialog.hide()
    if id=="choose":
        lab.choose_archive()
    elif id=="share":
        lab.share_archive()
    sync()

func transfer_result(result:String) -> void:
    if result.begins_with("saved\n"):
        progress.text="ZIP guardado en la carpeta elegida"
    elif result=="cancelled":
        progress.text="Cancelado · copia interna intacta"
    else:
        progress.text="Usa Último ZIP para reintentar"
        present_zip("El sistema no completó la operación. Vuelve a intentarlo.")
    sync()

func write_zip(path:String) -> void:
    progress.text="ZIP guardado" if lab.Reports.copy_to(lab.archive,path) else "Error · prueba otra carpeta"
