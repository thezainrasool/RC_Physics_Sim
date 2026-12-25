extends CanvasLayer
# All edits stay in a draft until the user chooses Save & use.
signal close_setup(applied: bool)
const FG = Color("f2f3f4")
const SOFT = Color("a4a8ae")
const TEAL = Color("dfff53")
const ACCENT = Color("dfff53")
const INK = Color("14160a")   # text on lime
const AMBER = Color("ffd08b")
const RED = Color("ff9b9b")
const GREEN = Color("dfff53")
# v1.2 design system: one strong ease-out for everything that enters, short
# durations, motion only on rare or occasional surfaces (never on keyboard-
# opened panels), and a reduced-motion switch that keeps fades only.
static var reduce_motion := false
static var _fonts := {}
static var _system: Font = null
var radio
var body: Control
var selected := ""
var draft := {}
var rows := []
var hint: Label
var device_list := []
var learn := -1
var start_values := []
var sweep := []
var cal_button: Button
var saving: Button
var preview_high := false
var sample_keys := {}
var mouse_at := Vector2.ZERO
var test_mouse := false
var mouse_value := Vector2.ZERO

func _ready():
    layer = 10
    visible = false

func open_panel(controller):
    radio = controller
    visible = true
    preview_high = false
    choose("keys" if radio.disconnected else radio.active)

func choose(id: String):
    selected = id
    draft = radio.load_profile(id)
    if id==radio.active: draft = radio.profile.duplicate(true)
    sample_keys.clear()
    mouse_value = Vector2.ZERO
    test_mouse = false
    build()

func style(color: String, border: String=""):
    var s := StyleBoxFlat.new()
    s.bg_color = Color(color)
    s.set_corner_radius_all(2)
    if border!="":
        s.set_border_width_all(1)
        s.border_color = Color(border)
    s.content_margin_left = 12
    s.content_margin_right = 12
    s.anti_aliasing_size = 0.8
    return s

# Type: TeX Gyre Heros (a free Helvetica) for menus, regular and bold, no
# tracking games. The flight HUD keeps the engine font ("hud_*" kinds).
static func font(kind: String) -> Font:
    if _fonts.has(kind): return _fonts[kind]
    if _system == null: _system = ThemeDB.fallback_font
    var v := FontVariation.new()
    if kind.begins_with("hud_"):
        v.base_font = _system
        match kind:
            "hud_heading": v.variation_embolden = 0.45
            "hud_caps":
                v.variation_embolden = 0.35
                v.spacing_glyph = 1
            "hud_number":
                v.variation_embolden = 0.5
                v.opentype_features = {"tnum": 1}
    else:
        var bold := kind in ["display", "heading", "caps", "number"]
        v.base_font = face("bold" if bold else "regular")
        if kind == "number": v.opentype_features = {"tnum": 1}
        if kind == "display": v.spacing_glyph = -1
    _fonts[kind] = v
    return v

static func face(weight: String) -> Font:
    var key := "face_" + weight
    if _fonts.has(key): return _fonts[key]
    var f := FontFile.new()
    var path := ProjectSettings.globalize_path("res://fonts/texgyreheros-%s.otf" % weight)
    if f.load_dynamic_font(path) != OK:
        if _system == null: _system = ThemeDB.fallback_font
        return _system
    f.hinting = TextServer.HINTING_LIGHT
    f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
    _fonts[key] = f
    return f

# Menus use Heros wherever a control has no font of its own.
static func use_menu_font():
    if _system == null: _system = ThemeDB.fallback_font
    ThemeDB.fallback_font = font("body")

# AeroBench dark theme: 101113 pages, 1a1c1f cards, 25282c fields, near-white
# text. Lime dfff53 (from packaging/brand) is kept for the mark, the primary
# action, slider levels, live readings and chart lines. Nothing else is coloured.

# Entrance for occasional surfaces: fade + small rise, strong ease-out,
# interruptible (kills the running tween and starts from the current value).
func enter(node: CanvasItem, rise:=12.0, delay:=0.0, duration:=0.24):
    if node.has_meta("enter_tween"):
        var old: Tween = node.get_meta("enter_tween")
        if old and old.is_valid(): old.kill()
    var home: Vector2 = node.get_meta("home", node.position)
    node.set_meta("home", home)
    if reduce_motion: rise = 0.0
    node.modulate.a = 0.0
    node.position = home + Vector2(0, rise)
    var t := node.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
    t.tween_property(node, "modulate:a", 1.0, duration*0.8).set_delay(delay)
    if rise != 0.0: t.tween_property(node, "position", home, duration).set_delay(delay)
    node.set_meta("enter_tween", t)
    return t

# A rounded surface. Large boxes become cards; thin strips stay flat rules.
func card(x,y,w,h,tint:="1a1c1f",border:="ffffff00",radius:=2):
    var p := Panel.new()
    var sb := StyleBoxFlat.new()
    sb.bg_color = Color(tint)
    sb.set_corner_radius_all(radius)
    sb.set_border_width_all(1)
    sb.border_color = Color(border)
    sb.anti_aliasing_size = 0.8
    p.add_theme_stylebox_override("panel", sb)
    p.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return put(p,x,y,w,h)

func put(node: Control,x,y,w,h):
    node.position = Vector2(x,y)
    node.size = Vector2(w,h)
    body.add_child(node)
    return node

func block(x,y,w,h,tint):
    if w>=60 and h>=40 and not (x==0 and y==0):
        return card(x,y,w,h,tint)
    var node = ColorRect.new()
    node.color = Color(tint)
    node.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return put(node,x,y,w,h)

func label_at(x,y,w,txt,px=15,col=FG):
    var lbl = Label.new()
    lbl.text = txt
    lbl.add_theme_font_size_override("font_size",px)
    if px>=28: lbl.add_theme_font_override("font",font("display"))
    elif px>=17: lbl.add_theme_font_override("font",font("heading"))
    else: lbl.add_theme_font_override("font",font("body"))
    lbl.add_theme_color_override("font_color",col)
    lbl.clip_text = true
    lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return put(lbl,x,y,w,px+11)

func skin(b,primary=false):
    b.focus_mode = Control.FOCUS_NONE
    b.add_theme_font_size_override("font_size",15)
    b.add_theme_font_override("font",font("heading") if primary else font("body"))
    var ink := INK if primary else FG
    b.add_theme_color_override("font_color",ink)
    b.add_theme_color_override("font_hover_color",ink if primary else Color.WHITE)
    b.add_theme_color_override("font_pressed_color",ink if primary else Color.WHITE)
    b.add_theme_stylebox_override("normal",style("dfff53" if primary else "25282c", "dfff53" if primary else "3a3e44"))
    b.add_theme_stylebox_override("hover",style("ecff8f" if primary else "33373d", "ecff8f" if primary else "6b7078"))
    b.add_theme_stylebox_override("pressed",style("c6e63c" if primary else "0a0b0c", "c6e63c" if primary else "6b7078"))
    b.add_theme_stylebox_override("disabled",style("25282c","2e3136"))
    b.add_theme_color_override("font_disabled_color",Color("6f747b"))
    # Press feedback: 0.97 on press, back on release. Pivot stays centred.
    b.resized.connect(func(): b.pivot_offset = b.size/2.0)
    b.button_down.connect(func(): press(b,0.97,0.1))
    b.button_up.connect(func(): press(b,1.0,0.16))

func press(b: Control, to: float, seconds: float):
    if b.has_meta("press_tween"):
        var old: Tween = b.get_meta("press_tween")
        if old and old.is_valid(): old.kill()
    var t := b.create_tween().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
    t.tween_property(b,"scale",Vector2.ONE*to,seconds)
    b.set_meta("press_tween",t)

func button(x,y,w,txt,cb,primary=false):
    var b = Button.new()
    skin(b,primary)
    b.text = txt
    b.pressed.connect(cb)
    return put(b,x,y,w,38)

func pick(x,y,w,items,index,cb):
    var b = OptionButton.new()
    skin(b)
    b.fit_to_longest_item = false
    b.clip_text = true
    for item in items: b.add_item(str(item))
    b.select(index)
    # Dropdown list in the same material as the panels.
    var menu: PopupMenu = b.get_popup()
    var sheet: StyleBoxFlat = style("25282c","3a3e44")
    sheet.set_content_margin_all(6)
    menu.add_theme_stylebox_override("panel",sheet)
    menu.add_theme_stylebox_override("hover",style("33373d"))
    menu.add_theme_color_override("font_color",FG)
    menu.add_theme_color_override("font_hover_color",Color.WHITE)
    menu.add_theme_font_size_override("font_size",15)
    menu.add_theme_constant_override("v_separation",8)
    b.item_selected.connect(cb)
    return put(b,x,y,w,38)

func slider(x,y,w,c,key,lo,hi):
    var bar = HSlider.new()
    bar.focus_mode = Control.FOCUS_NONE
    bar.min_value = lo
    bar.max_value = hi
    bar.step = 1
    bar.value = c[key]
    bar.add_theme_stylebox_override("slider",style("3a3e44"))
    bar.add_theme_stylebox_override("grabber_area",style("dfff53"))
    bar.add_theme_stylebox_override("grabber_area_highlight",style("ecff8f"))
    for part in ["slider","grabber_area","grabber_area_highlight"]:
        var track = bar.get_theme_stylebox(part)
        track.content_margin_top=2
        track.content_margin_bottom=2
        track.content_margin_left=0
        track.content_margin_right=0
    bar.tooltip_text = "Scroll or drag to adjust "+key+" (%)"
    var value = label_at(x+w-39,y-5,39,str(int(c[key])),15)
    value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    bar.value_changed.connect(func(v): c[key]=int(v); value.text=str(int(v)))
    put(bar,x,y,w-39,18)

func lime_track(bar: HSlider):
    for part in ["slider","grabber_area","grabber_area_highlight"]:
        var track: StyleBoxFlat = style({"slider":"3a3e44","grabber_area":"dfff53","grabber_area_highlight":"ecff8f"}[part])
        track.set_content_margin_all(0)
        track.content_margin_top = 3
        track.content_margin_bottom = 3
        bar.add_theme_stylebox_override(part, track)

func axis_name(i):
    if selected.begins_with("pad") and i<6:
        return ["Left X","Left Y","Right X","Right Y","LT","RT"][i]
    return "Axis "+str(i+1)

func switches(x,title,key):
    label_at(x,484,175,title,13,SOFT)
    var ids = [""]
    var names = ["Unassigned"]
    var pad = selected.begins_with("pad")
    var xbox = ["A","B","X","Y","View","Guide","Menu","L stick","R stick","LB","RB","D-pad up","D-pad down","D-pad left","D-pad right"]
    for j in range(15 if pad else 32):
        if pad and j in [0,1,3]: continue
        names.append(xbox[j] if pad else "Button "+str(j+1))
        ids.append("b"+str(j))
    for j in range(radio.devices[selected].axes.size()):
        for sign_char in ["+","-"]:
            names.append(axis_name(j)+" "+sign_char)
            ids.append(sign_char+str(j))
    pick(x,509,170,names,maxi(0,ids.find(draft[key])),func(i): draft[key]=ids[i])

func build():
    if body:
        body.hide()
        body.queue_free()
    body = Control.new()
    add_child(body)
    body.size = Vector2(1280,720)
    rows = []
    learn = -1
    sweep = []
    device_list = radio.devices.keys()
    var local = selected in radio.LOCAL
    block(0,0,1280,720,"101113")
    label_at(46,28,490,"Flight controls",30)
    label_at(46,66,800,"Input setup. Paused.",14,SOFT)
    button(930,39,142,"Defaults",func(): draft=radio.defaults(selected); build())
    button(1084,39,150,"Cancel   Esc",func(): close_setup.emit(false))
    label_at(46,104,500,"Input device",14,SOFT)
    var names = []
    for id in device_list:
        var prefix = "USB  /  " if id.begins_with("usb") else ("Gamepad  /  " if id.begins_with("pad") else "")
        names.append(prefix+radio.devices[id].name)
    pick(46,130,405,names,device_list.find(selected),func(i): choose(device_list[i]))
    if not local:
        label_at(468,104,350,"Stick preset",14,SOFT)
        pick(468,130,245,["Mode 1  ·  Right power","Mode 2  ·  Left power"],draft.layout-1,
            func(i): draft=radio.defaults(selected,i+1); build())
        cal_button = button(730,130,240,"Calibrate travel",calibrate)
        cal_button.tooltip_text = "Center roll, pitch and yaw. Set throttle to idle, then click to begin."
    else:
        label_at(473,107,520,"Quick switch",14,SOFT)
        label_at(473,137,530,"K   Keyboard        J   Mouse        G   Gamepad",16)
    button(989,130,245,"Preview   /   "+("High rates" if preview_high else "Low rates"),toggle_preview)
    block(46,193,1188,274,"1a1c1f")
    block(46,193,1188,43,"25282c")
    for pair in [[64,"Channel"],[225,"Input"],[457,"Reverse"],[560,"Dead %"],[687,"Expo %"],[819,"Low %"],[956,"High %"],[1089,"Trim %"]]:
        label_at(pair[0],202,133,pair[1],13,SOFT)
    for i in range(4):
        var y = 236+i*57
        var c = draft.channels[i]
        if i: block(64,y,1149,1,"2e3136")
        label_at(64,y+5,101,radio.LABELS[i],16)
        var reading = label_at(146,y+6,64,"0%",14,TEAL)
        reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
        block(64,y+37,145,5,"0a0b0c")
        var meter = block(64,y+37,0,5,"dfff53")
        rows.append([reading,meter])
        if local:
            var desc = ["A   /   D","↑   /   ↓","Q   /   E","W   /   S"]
            if selected=="mouse": desc=["Drag left / right","Drag up / down","Q   /   E","Scroll   ·   W / S"]
            label_at(225,y+15,222,desc[i],15)
        else:
            var options = []
            for j in range(radio.devices[selected].axes.size()): options.append(axis_name(j))
            var channel = pick(225,y+10,116,options,c.axis,func(j): assign_axis(i,j))
            channel.tooltip_text = "Min %.3f     Center %.3f     Max %.3f" % [c.lo,c.mid,c.hi]
            button(349,y+10,84,"Learn",func(): begin_learn(i))
        if not local or i!=3:
            var inv = button(459,y+10,77,"Yes" if c.reverse else "No",func(): c.reverse=not c.reverse; build())
            if c.reverse: inv.add_theme_color_override("font_color",TEAL)
        if not local or (selected=="mouse" and i<2):
            slider(560,y+20,109,c,"dead",0,35)
            slider(687,y+20,115,c,"expo",0,100)
        else: label_at(562,y+15,232,"Digital input",14,SOFT)
        if i!=3:
            slider(819,y+20,117,c,"low",1,100)
            slider(956,y+20,117,c,"high",1,100)
            slider(1089,y+20,122,c,"trim",-25,25)
        else: label_at(820,y+15,369,"Throttle always uses full travel",14,SOFT)
    if not local:
        switches(46,"RESET SWITCH","reset")
        switches(234,"DUAL RATES","rate")
        label_at(422,484,212,"Throttle idle",14,SOFT)
        pick(422,509,191,["At endpoint","At center"],int(draft.center_idle),func(i): draft.center_idle=(i==1))
        label_at(640,491,580,"Center steering and set throttle to idle before calibration.",16)
        label_at(640,520,590,"Pull back to lift the nose. Hover over an input to see its limits.",14,SOFT)
    else:
        label_at(46,484,650,"Try the controls",17,FG)
        label_at(46,512,1100,"Hold the flight keys to preview output. F toggles rates during flight. Shift temporarily selects high rates.",16)
        label_at(46,541,1100,"Drag here to test the mouse. Release to center. Scroll during flight to change power." if selected=="mouse" else "Choose Mouse + keyboard for drag steering, or connect a controller to map its axes.",15,SOFT)
    block(46,601,1188,1,"0a0b0c")
    hint = label_at(46,632,955,"",16,TEAL)
    saving = button(1023,625,211,"Save & use",apply,true)
    message("Changes apply when saved. Press P to resume flight.")
    update_view()

func toggle_preview():
    preview_high = not preview_high
    build()

func message(txt,warning=false):
    hint.text = txt
    hint.add_theme_color_override("font_color", AMBER if warning else TEAL)

func apply():
    var issue = radio.issue(selected,draft)
    if issue or not sweep.is_empty() or learn>=0:
        message(issue if issue else "Finish calibration first.",true)
        return
    if not radio.select(selected,draft,true):
        message("Unable to save this profile. Check your user data folder.",true)
        return
    close_setup.emit(true)

func assign_axis(channel,j):
    var c = draft.channels[channel]
    for other in draft.channels:
        if other.axis==j:
            other.axis=c.axis
            other.lo=-1.0
            other.hi=1.0
            other.mid=0.0
    c.axis=j
    c.lo=-1.0
    c.hi=1.0
    c.mid=0.0
    if selected.begins_with("pad") and j in [4,5] and channel==3:
        draft.center_idle = true
        c.reverse = false
    build()

func begin_learn(i):
    if not sweep.is_empty(): return
    if learn==i:
        learn = -1
        message("Learning canceled.")
        return
    learn=i
    start_values=radio.devices[selected].axes.duplicate()
    message(["Roll right.","Push the nose down.","Yaw right.","Increase throttle."][i]+" Move only this control. Click Learn again to cancel.")

func calibrate():
    if learn>=0: return
    if sweep.is_empty():
        var raw = radio.devices[selected].axes
        for c in draft.channels:
            var x = raw[c.axis]
            sweep.append([x,x,x])
        cal_button.text="Finish travel"
        message("Move all sticks to both limits, then return to center and idle. Click Finish travel.")
        return
    for i in range(4):
        var a = sweep[i]
        if a[2]-a[0]<0.4 or (i!=3 and minf(a[1]-a[0],a[2]-a[1])<0.15):
            message("More travel needed on "+radio.LABELS[i]+". Move through the full range, or cancel and restart at neutral.",true)
            return
    for i in range(4):
        var c = draft.channels[i]
        var a = sweep[i]
        c.lo=a[0]
        c.hi=a[2]
        c.mid=a[1] if i!=3 else (a[2]+a[0])/2.0
        if i==3:
            if minf(a[1]-a[0],a[2]-a[1])<0.1:
                draft.center_idle=false
                c.reverse=a[1]>c.mid
            elif draft.center_idle: c.mid=a[1]
    build()
    message("Travel captured. Check directions and idle before saving.")

func preview_input(event):
    if event is InputEventKey: sample_keys[event.keycode]=event.pressed
    if selected=="mouse":
        if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
            test_mouse = event.pressed and event.position.y>477 and event.position.y<595
            mouse_at=event.position
            mouse_value=Vector2.ZERO
        if event is InputEventMouseMotion and test_mouse:
            mouse_value=((event.position-mouse_at)/110.0).clamp(Vector2(-1,-1),Vector2(1,1))

func update_view():
    if not visible: return
    if device_list!=radio.devices.keys():
        if not radio.devices.has(selected):
            choose("keys")
            message("Controller disconnected. Select a device to continue.",true)
        else:
            build()
        return
    var raw = radio.devices[selected].axes
    if learn>=0:
        var strongest = 0.35
        var winner = -1
        for j in range(raw.size()):
            var moved = absf(raw[j]-start_values[j])
            if moved>strongest:
                strongest=moved
                winner=j
        if winner>=0:
            draft.channels[learn].reverse=raw[winner]<start_values[winner]
            var mapped = learn
            assign_axis(learn,winner)
            message("Mapped "+radio.LABELS[mapped]+" to "+axis_name(winner)+". Check direction in the channel monitor.")
    if not sweep.is_empty():
        for j in range(4):
            var x = raw[draft.channels[j].axis]
            sweep[j][0]=minf(sweep[j][0],x)
            sweep[j][2]=maxf(sweep[j][2],x)
    var out = radio.outputs(selected,draft,preview_high)
    if selected in radio.LOCAL:
        for i in range(4):
            var x = float(sample_keys.get([KEY_D,KEY_UP,KEY_E,KEY_W][i],false))-float(sample_keys.get([KEY_A,KEY_DOWN,KEY_Q,KEY_S][i],false))
            if test_mouse and i<2: x=mouse_value.x if i==0 else -mouse_value.y
            out[i]=radio.curve(x,draft.channels[i],i==3,preview_high,true)
    for i in range(4):
        var value = out[i]
        rows[i][0].text="%d%%" % roundi(value*100)
        var meter = rows[i][1]
        meter.size.x=absf(value)*(145 if i==3 else 72.5)
        meter.position.x=64 if i==3 else 136.5+minf(value,0)*72.5
