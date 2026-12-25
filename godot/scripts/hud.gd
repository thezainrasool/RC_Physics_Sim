extends CanvasLayer

var conditions_label: Label
var fields := []
var status: Label
var nameplate: Label
var alert: Label
var help: Label
var throttle: ColorRect
var source: Label
var drag := preload("res://scripts/mouse_stick.gd").new()

func panel(x,y,w,h,color):
    var rect := ColorRect.new()
    rect.color = Color(color)
    rect.position = Vector2(x,y)
    rect.size = Vector2(w,h)
    add_child(rect)
    return rect

func title(x,y,txt,size,color="f6fbff") -> Label:
    var label := Label.new()
    label.position = Vector2(x,y)
    label.text = txt
    label.add_theme_color_override("font_color",Color(color))
    label.add_theme_font_size_override("font_size",size)
    add_child(label)
    return label

func _ready():
    panel(448,22,384,64,"101f31e8")
    source = title(448,28,"KEYBOARD    /    LOW    •    F1   Controls",15,"71efdb")
    source.size.x=384
    source.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    conditions_label=title(448,56,"F2   Conditions",13,"e3f3ff")
    conditions_label.size.x=384
    conditions_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    add_child(drag)
    drag.visible=false
    panel(24,22,340,64,"101f31e8")
    panel(24,22,5,64,"38d9c4")
    nameplate = title(43,30,"RC FLIGHT",19)
    status = title(43,57,"CONNECTING",13,"71efdb")
    panel(888,22,368,64,"101f31e8")
    title(906,30,"1   Takeoff      2   Cruise      3   Landing",16)
    title(906,57,"4   Loop          5   Barrel roll     M   Manual",14,"b9d0df")
    panel(24,596,1232,74,"101f31ed")
    var names = ["AIRSPEED    m/s","HEIGHT    m AGL","AOA    deg","THROTTLE    %","MOTOR    rpm","RANGE    m","SIM TIME    s"]
    for i in range(7):
        var x = 44+176*i
        title(x,604,names[i],13,"a9c4d5")
        fields.append(title(x,622,"—",26))
        if i: panel(x-20,610,1,46,"465666")
    throttle = panel(572,661,0,3,"38d9c4")
    panel(24,670,1232,31,"0c1725f2")
    help = title(44,675,"W / S  Power     X  Cut     A / D  Roll     ↑ / ↓  Pitch     Q / E  Yaw     Shift  Full throw     C B O V  Views     T  Smoke     P  Pause     R  Reset     Tab  Aircraft     Esc  Hangar",14,"d7e4ee")
    alert = title(0,105,"",20,"ffcb74")
    alert.size = Vector2(1280,34)
    alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    alert.add_theme_constant_override("outline_size",7)
    alert.add_theme_color_override("font_outline_color",Color("152236"))

func refresh(s: Dictionary, chase: bool, lost: bool):
    if lost and not s.is_empty():
        alert.text = "Flight link lost   /   paused until the host answers"
        return
    if lost or s.is_empty():
        alert.text = "Waiting for JSBSim on localhost"
        return
    nameplate.text = str({"aeroscout_s2":"AeroScout S 2","rascal":"Rascal 110"}.get(s.model,s.model)).left(19)+"    /    "+("CHASE" if chase else "PILOT")
    var mode = "ON GROUND" if s.wow else ("SETTLING" if s.t<0.25 and s.speed<0.5 else "AIRBORNE")
    status.text = s.case.replace("_"," ").to_upper()+"    •    "+mode+"    •    120 Hz"
    alert.text = ""
    if s.error: alert.text = "Flight model stopped   /   R to reset"
    elif s.done: alert.text = "Demo complete   /   R to repeat    M for manual"
    elif s.paused: alert.text = "Paused   /   P to resume"
    elif s.speed>=0.5 and s.alpha>=s.stall and not s.wow: alert.text = "HIGH ANGLE OF ATTACK"
    elif not s.wow and s.get("stall_mps",0.0)>0 and s.speed<1.2*s.stall_mps and s.alt_m>1.0: alert.text = "LOW AIRSPEED   /   lower the nose, add power"
    if s.case!="manual" and not s.done:
        help.text = "Space   Take control in flight       C B O V   Views       P   Pause       R   Restart demo       M   Manual on runway       Tab   Aircraft       Esc   Hangar"
    else:
        help.text = "W / S  Power     X  Cut     A / D  Roll     ↑ / ↓  Pitch     Q / E  Yaw     Shift  Full throw     C B O V  Views     T  Smoke     P  Pause     R  Reset     Tab  Aircraft     Esc  Hangar"
    var values = [s.speed,s.alt_m,s.alpha,s.thr*100,s.rpm,Vector3(s.pos[0],0,s.pos[2]).length(),s.t]
    for i in range(7):
        fields[i].text = ("%0.0f" if i in [3,4] else "%0.1f") % values[i]
    if s.speed<0.5: fields[2].text = "—"
    throttle.size.x = 135*s.thr

func show_input(radio,held,notice,mode,paused):
    var name_short = {"keys":"KEYBOARD","mouse":"MOUSE"}.get(radio.active,"GAMEPAD" if radio.active.begins_with("pad") else "USB RADIO")
    var high = radio.high or held.get(KEY_SHIFT,false)
    source.text = "%s    /    %s    •    F1   Controls" % [name_short, "HIGH" if high else "LOW"]
    if radio.active=="mouse" and mode=="manual":
        help.text = "Drag  Steer     Scroll or W / S  Power     Q / E  Yaw     X  Cut     F  Rates     C B O V  Views     T  Smoke     P  Pause     R  Reset     K  Keyboard     G  Gamepad"
    elif radio.active not in radio.LOCAL and mode=="manual":
        help.text = "F1  Mapping     F  Rates     X  Cut power     C B O V  Views     T  Smoke     P  Pause     R  Reset     K  Keyboard     J  Mouse     Tab  Aircraft     Esc  Hangar"
    elif mode=="manual":
        help.text = "W / S  Power     X  Cut     A / D  Roll     ↑ / ↓  Pitch     Q / E  Yaw     F  Rates     C B O V  Views     T  Smoke     P  Pause     R  Reset     J  Mouse     G  Gamepad     Tab  Aircraft"
    if notice!="": alert.text=notice
    elif radio.interlock and not paused and mode=="manual":
        alert.text="Power locked    /    Return throttle to idle"
    drag.visible = radio.dragging and not paused and mode=="manual"
    if drag.visible:
        drag.position=radio.drag_start
        drag.stick=radio.stick
        drag.queue_redraw()

func show_weather(s,station,chase,zoom,label:=""):
    var w = s.wind
    var speed = Vector2(w[0],w[1]).length()
    var wind_text = "Calm" if speed<.05 else "From %03d°   %.1f m/s"%[posmod(roundi(rad_to_deg(atan2(-w[1],-w[0]))),360),speed]
    conditions_label.text = "F2   Field     •     "+wind_text+"     •     %.2f kg/m³"%s.density
    var view = label if label!="" else ("Chase" if chase else ["Threshold","Midfield","Far end","Close"][station])
    nameplate.text = nameplate.text.split("    /")[0]+"   /   "+view+"   %.1f×"%zoom
    if s.get("collision","")!="": alert.text=s.collision+"    /    R to reset"
