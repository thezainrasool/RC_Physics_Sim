extends RefCounted
# Axis order throughout this file is roll, pitch (push positive), yaw, power.
const LABELS = ["Roll", "Pitch", "Yaw", "Throttle"]
const LOCAL = ["keys","mouse"]
var devices := {}
var active := "keys"
var profile := {}
var path := "user://controls-v1.cfg"
var high := false
var interlock := false
var dragging := false
var drag_start := Vector2.ZERO
var stick := Vector2.ZERO
var last_buttons := []
var last_reset := false
var last_rate := false
var disconnected := false

func _init():
    refresh({})
    profile = defaults("keys")

func refresh(raw: Dictionary):
    devices = {
        "keys":{"name":"Keyboard","guid":"keys","axes":[],"buttons":[]},
        "mouse":{"name":"Mouse + keyboard","guid":"mouse","axes":[],"buttons":[]}
    }
    for id in Input.get_connected_joypads():
        var axes = []
        var buttons = []
        for a in range(6):
            axes.append(Input.get_joy_axis(id,a))
        for b in range(15):
            if Input.is_joy_button_pressed(id,b): buttons.append(b)
        var label = Input.get_joy_name(id)
        devices["pad"+str(id)] = {"name":label if label else "Gamepad "+str(id),
            "guid":"pad-"+Input.get_joy_guid(id)+"-"+label, "axes":axes,"buttons":buttons}
    for key in raw:
        if key.begins_with("usb") and raw[key].axes.size()>=4:
            devices[key] = raw[key]
    if not devices.has(active): disconnected = true

func defaults(id: String, layout:=2) -> Dictionary:
    var local = id in LOCAL
    var gamepad = id.begins_with("pad")
    var low = [23,28,32] if id=="keys" else [60,56,40]
    var mapping = [2,3,0,1] if layout==2 else [2,1,0,3]
    var channels = []
    for i in range(4):
        channels.append({"axis":mapping[i], "reverse":not local and (i==1 or i==3),
            "lo":-1.0, "mid":0.0, "hi":1.0, "dead":0 if local else (8 if gamepad else 3),
            "expo":0 if i==3 or id=="keys" else 25, "trim":0, "low":low[i] if i<3 else 100, "high":100})
    return {"layout":layout, "channels":channels, "center_idle":gamepad,
        "reset":"b2" if gamepad else "", "rate":"b9" if gamepad else ""}

func issue(id: String, p: Dictionary) -> String:
    if not devices.has(id): return "Device unavailable. Choose a connected input."
    if not p.get("channels") is Array or p.channels.size()!=4 or p.get("layout") not in [1,2]: return "Invalid profile"
    if not p.get("center_idle") is bool: return "Invalid throttle setting"
    var used = []
    for c in p.channels:
        if not c is Dictionary or not c.get("reverse") is bool: return "Invalid channel"
        for k in ["axis","lo","mid","hi","dead","expo","trim","low","high"]:
            if not (c.get(k) is float or c.get(k) is int) or not is_finite(c[k]): return "Invalid channel value"
        if c.dead<0 or c.dead>35 or c.expo<0 or c.expo>100 or absf(c.trim)>25 or c.low<1 or c.low>100 or c.high<1 or c.high>100:
            return "Channel value out of range"
        if c.lo< -1.01 or c.hi>1.01 or c.mid-c.lo<0.04 or c.hi-c.mid<0.04: return "Repeat endpoint calibration"
        if id in LOCAL: continue
        if c.axis<0 or c.axis!=int(c.axis) or c.axis>=devices[id].axes.size(): return "Choose an available axis"
        if c.axis in used: return "Assign a different axis to each channel"
        used.append(c.axis)
    for k in ["reset","rate"]:
        var binding = p.get(k)
        if not binding is String: return "Invalid switch"
        if binding=="" or id in LOCAL: continue
        var n = binding.substr(1).to_int()
        if binding.left(1) not in ["b","+","-"] or n<0 or binding.substr(1)!=str(n): return "Invalid switch"
        if binding.begins_with("b"):
            if n>31 or (id.begins_with("pad") and n in [0,1,3]): return "A, B and Y are reserved"
        elif n>=devices[id].axes.size() or n in used: return "Switch axis already in use"
    if p.reset!="" and p.reset==p.rate: return "Use separate switches for reset and rates"
    return ""

func section(id):
    return "input_"+str(devices[id].guid).sha256_text()

func load_profile(id):
    var f := ConfigFile.new()
    if f.load(path)==OK:
        var p = f.get_value(section(id),"profile",{})
        if p is Dictionary and issue(id,p)=="": return p
    return defaults(id)

func select(id: String, p: Dictionary, save:=false) -> bool:
    if issue(id,p)!="": return false
    if save:
        var f := ConfigFile.new()
        var status = f.load(path)
        if status!=OK and status!=ERR_FILE_NOT_FOUND: return false
        f.set_value(section(id),"profile",p)
        if f.save(path)!=OK: return false
    active = id
    profile = p.duplicate(true)
    high = false
    disconnected = false
    clear()
    last_buttons = devices[id].buttons.duplicate()
    last_reset = switched(p.reset)
    last_rate = switched(p.rate)
    return true

func clear():
    interlock = active not in LOCAL
    dragging = false
    stick = Vector2.ZERO

static func curve(x: float, c: Dictionary, power: bool, use_high: bool, center_idle: bool) -> float:
    var norm = (x-c.mid) / maxf(0.04,c.hi-c.mid if x>=c.mid else c.mid-c.lo)
    if power and not center_idle:
        norm = clampf((x-c.lo)/maxf(c.hi-c.lo,0.08),0.0,1.0)
        if c.reverse: norm = 1.0-norm
    elif c.reverse: norm = -norm
    norm = clampf(norm,0.0 if power else -1.0,1.0)
    var d = c.dead*0.01
    var y = signf(norm)*maxf(0.0,(absf(norm)-d)/(1.0-d))
    y = lerpf(y,y*y*y,c.expo*0.01)
    if power: return y
    return clampf(y*(c.high if use_high else c.low)*0.01 + c.trim*0.01,-1,1)

func outputs(id: String, p: Dictionary, use_high: bool) -> Vector4:
    var out := Vector4.ZERO
    if not devices.has(id) or id in LOCAL: return out
    var raw = devices[id].axes
    for i in range(4):
        var c = p.channels[i]
        if c.axis>=0 and c.axis<raw.size():
            out[i] = curve(raw[c.axis],c,i==3,use_high,p.center_idle)
    return out

func switched(code: String) -> bool:
    if code.is_empty() or not devices.has(active): return false
    var n = code.substr(1).to_int()
    var dev = devices[active]
    if code.begins_with("b"): return n in dev.buttons
    return n<dev.axes.size() and dev.axes[n]*(1 if code.begins_with("+") else -1)>0.65

func edges() -> Array:
    var result = []
    if disconnected or active in LOCAL: return result
    var now = devices[active].buttons
    if active.begins_with("pad"):
        for b in [0,1,3]:
            if b in now and b not in last_buttons: result.append([KEY_P,KEY_X,0,KEY_C][b])
    var reset_now = switched(profile.reset)
    var rate_now = switched(profile.rate)
    if reset_now and not last_reset: result.append(KEY_R)
    if rate_now and not last_rate: high = not high
    last_reset = reset_now
    last_rate = rate_now
    last_buttons = now.duplicate()
    return result

func mouse(event, power: float) -> float:
    if event is InputEventMouseButton:
        if event.button_index==MOUSE_BUTTON_LEFT:
            dragging = event.pressed
            drag_start = event.position
            stick = Vector2.ZERO
        elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
            power += 0.04 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -0.04
    if event is InputEventMouseMotion and dragging:
        stick = ((event.position-drag_start)/110.0).clamp(Vector2(-1,-1),Vector2(1,1))
    return clampf(power,0.0,1.0)

func fly(current: Vector4, held: Dictionary, dt: float) -> Vector4:
    var full = high or held.get(KEY_SHIFT,false)
    if active not in LOCAL:
        if disconnected: return Vector4.ZERO
        var cmd = outputs(active,profile,full)
        if held.get(KEY_X,false) or (active.begins_with("pad") and 1 in devices[active].buttons):
            interlock = true
        elif cmd.w<=0.04: interlock = false
        if interlock: cmd.w = 0
        return cmd
    var inputs = Vector3(float(held.get(KEY_D,false))-float(held.get(KEY_A,false)),
        float(held.get(KEY_UP,false))-float(held.get(KEY_DOWN,false)),
        float(held.get(KEY_E,false))-float(held.get(KEY_Q,false)))
    if active=="mouse" and dragging:
        inputs.x = stick.x
        inputs.y = -stick.y
    for i in range(3):
        var c = profile.channels[i]
        var target = curve(inputs[i],c,false,full,false)
        current[i] = move_toward(current[i],target,dt*[1.9,1.7,2.0][i])
    current.w = clampf(current.w+(float(held.get(KEY_W,false))-float(held.get(KEY_S,false)))*dt*0.48,0,1)
    if held.get(KEY_X,false): current.w = 0.0
    return current
