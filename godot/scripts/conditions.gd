extends "res://scripts/setup.gd"
# Reuse the controls panel's typography, buttons and dropdowns.
signal apply_conditions(weather: Dictionary, pilot: int, magnification: float)
var presets = JSON.parse_string(FileAccess.get_file_as_string("res://field.json")).presets
var windrose
var controls = {}
var pad_index := 0
var zoom := 1.0
var effect: Button
var preset_buttons = []
var field_label: Label

func edit(weather, index, scale):
    draft=weather.duplicate(true)
    pad_index=index
    zoom=scale
    visible=true
    if body:
        windrose.get_parent().remove_child(windrose)
        body.hide()
        body.queue_free()
    body=Control.new()
    body.size=Vector2(1280,720)
    add_child(body)
    block(0,0,1280,720,"0b1826")
    block(46,30,4,58,"57e4ca")
    label_at(66,25,800,"Flying field",31)
    label_at(67,65,1050,"RUNWAY 36  /  18     •     SIMULATION PAUSED",13,TEAL)
    button(1070,36,158,"Cancel    Esc",func(): visible=false)
    preset_buttons=[]
    for i in range(presets.size()):
        preset_buttons.append(button(46+239*i,111,229,presets[i].name,func(): load_preset(i)))
    block(46,172,647,407,"112639")
    block(713,172,516,407,"112639")
    label_at(68,189,440,"WEATHER AT FIELD ELEVATION",14,TEAL)
    controls.clear()
    var fields=[["wind","Steady wind",0,10,.25,"m/s"],["direction","From",0,360,5,"°"],["gust","Gust increase",0,5,.25,"m/s"],["turbulence","Turbulence",0,2,.1,"m/s"],["temperature","Air temperature",-15,45,1,"°C"],["elevation","Field elevation",0,3000,50,"m"]]
    for i in range(fields.size()): add_control(fields[i],230+i*48)
    effect=button(67,524,247,"",func(): draft.ground_effect=not draft.ground_effect; refresh_weather())
    label_at(328,530,348,"Reduce induced drag near the ground",14,SOFT)
    if not windrose: windrose=preload("res://scripts/windrose.gd").new()
    put(windrose,752,203,182,182)
    field_label=label_at(965,225,258,"",17,FG)
    field_label.size.y=156
    label_at(741,397,450,"PILOT STATION",13,SOFT)
    pick(741,425,460,["Threshold   ·   west side","Midfield   ·   west side","Far end   ·   west side","Close inspection"],pad_index,func(i): pad_index=i)
    label_at(741,477,450,"CAMERA MAGNIFICATION",13,SOFT)
    var mag=HSlider.new()
    mag.min_value=.6
    mag.max_value=2.0
    mag.step=.05
    mag.value=zoom
    mag.focus_mode=Control.FOCUS_NONE
    var readout=label_at(1130,512,90,"%.2f×"%zoom,17,TEAL)
    mag.value_changed.connect(func(v): zoom=v; readout.text="%.2f×"%v)
    put(mag,741,516,358,23)
    label_at(46,609,870,"Applying restarts this flight with the selected conditions.",17)
    label_at(46,640,873,"C   Camera       V   Station       – / +   Zoom       0   Reset zoom       P   Resume after cancel",14,SOFT)
    button(949,620,280,"Apply & restart",commit,true)
    refresh_weather()

func add_control(f,y):
    var k=f[0]
    label_at(68,y,184,f[1],16)
    var bar=HSlider.new()
    bar.min_value=f[2]
    bar.max_value=f[3]
    bar.step=f[4]
    bar.value=draft[k]
    bar.focus_mode=Control.FOCUS_NONE
    var readout=label_at(562,y,105,"",16,FG)
    readout.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
    controls[k]=[bar,readout,f[5]]
    bar.value_changed.connect(func(val): draft[k]=val; refresh_weather())
    put(bar,239,y+4,308,24)

func commit():
    visible=false
    apply_conditions.emit(draft.duplicate(true),pad_index,zoom)

func load_preset(i):
    draft=presets[i].values.duplicate()
    refresh_weather()

func refresh_weather():
    for k in controls:
        var row=controls[k]
        row[0].set_value_no_signal(draft[k])
        row[1].text=str(snappedf(draft[k],.01))+" "+row[2]
    for i in range(presets.size()):
        var active = presets[i].values==draft
        preset_buttons[i].add_theme_color_override("font_color",TEAL if active else FG)
        preset_buttons[i].add_theme_stylebox_override("normal",style("154643","57e4ca") if active else style("20364a","365065"))
    var a=deg_to_rad(draft.direction)
    var wind=draft.wind
    var along=wind*cos(a)
    var cross=wind*sin(a)
    var head="Tailwind" if along<-.01 else "Headwind"
    var side="From left" if cross<-.01 else "From right"
    field_label.text="FROM   %03d°\n\n%s    %.1f m/s\n%s    %.1f m/s\nWind + gust  %.1f m/s"%[int(draft.direction)%360,head,absf(along),side,absf(cross),wind+draft.gust]
    effect.text="Ground effect     "+("ON" if draft.ground_effect else "OFF")
    windrose.heading=a
    windrose.calm=wind+draft.gust==0
    windrose.queue_redraw()
