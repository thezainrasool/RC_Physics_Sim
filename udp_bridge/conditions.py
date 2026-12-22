"""Airfield atmosphere and deterministic gusts. All external units are SI."""
import json
import math
from pathlib import Path

FT = 0.3048
FIELD = json.loads((Path(__file__).resolve().parents[1]/"godot/field.json").read_text())
RANGES = {"wind": (0,10), "direction": (0,360), "gust": (0,5), "turbulence": (0,2),
          "temperature": (-15,45), "elevation": (0,3000)}
DEFAULT = FIELD["presets"][0]["values"]


def settings(source):
    if not isinstance(source, dict):
        raise ValueError("Expected conditions")
    out = DEFAULT.copy()
    for key, (low, high) in RANGES.items():
        value = source.get(key, out[key])
        if type(value) not in (int, float) or not low <= value <= high:
            raise ValueError(f"Invalid {key}")
        out[key] = value
    out["ground_effect"] = source.get("ground_effect", False)
    if type(out["ground_effect"]) is not bool:
        raise ValueError("Invalid ground effect")
    return out


def wind_at(c, t):
    # Direction FROM in degrees clockwise from north, output points downwind.
    heading = math.radians(c["direction"])
    pulse = max(0.0, math.sin(t*0.82))**4
    speed = c["wind"] + c["gust"]*pulse
    k = c["turbulence"]
    n = -speed*math.cos(heading)
    e = -speed*math.sin(heading)
    if not k:
        return n, e, 0.
    def noise(a,b,d):
        return k * (.51*math.sin(t*a) + .32*math.sin(t*b) + .17*math.sin(t*d))
    return n+noise(1.42,4.96,11.1), e+noise(1.8,5.2,9.7), 0.55*noise(2.43,6.1,13.3)


def drag_factor(height, span, area, lift, drag, qarea):
    # Approximate loss of induced drag near the surface. Limit the correction
    # to a fraction of the measured drag and avoid dividing near zero speed.
    if height>=span or qarea<0.05 or drag<=0 or height<0:
        return 1.
    induced = lift**2 / (qarea * math.pi * .8 * span**2/area)
    reduction = (1-(height/span)**2)/(1+(16*height/span)**2)
    return 1.-min(.4, reduction*induced/drag)


def impact(x,h,z,phi,theta,psi,span,objects):
    # Broad phase against simple obstacle envelopes, then sample the centerline
    # and span in world space. Ground reactions remain in JSBSim.
    if math.hypot(x,z+75)>455: return "Field boundary"
    if h>FIELD["max_height"]+span: return ""
    cp,sp,ct,st,cy,sy = math.cos(phi),math.sin(phi),math.cos(theta),math.sin(theta),math.cos(psi),math.sin(psi)
    lateral = (cy*cp+sy*st*sp, -ct*sp, sy*cp-cy*st*sp)
    nose = (sy*ct,st,-cy*ct)
    for obj in objects:
        dx, dz = x-obj["x"], z-obj["z"]
        if abs(dx)>obj["w"]/2+span or abs(dz)>obj["d"]/2+span or h>obj["height"]+span:
            continue
        for vector, points in ((lateral,range(-8,9)),(nose,range(-7,6))):
            for j in points:
                dist = j*span/16
                if h+dist*vector[1] > obj["height"]+.05: continue
                if abs(dx+dist*vector[0])<=obj["w"]*.5+.09 and abs(dz+dist*vector[2])<=obj["d"]*.5+.09:
                    return obj["name"]
    return ""
