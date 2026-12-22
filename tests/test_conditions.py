"""Integration and geometry checks for field conditions."""
import math

import pytest

from udp_bridge.conditions import FIELD, drag_factor, impact, settings, wind_at
from udp_bridge.sim_server import FT, Simulation

ZERO=(0.,)*4


@pytest.mark.parametrize('direction,expected',[(0,(-3,0,0)),(90,(0,-3,0)),(180,(3,0,0)),(270,(0,3,0))])
def test_jsbsim_wind(direction,expected):
    sim=Simulation('aeroscout_s2','cruise',{'wind':3,'direction':direction})
    for _ in range(5):
        sim.advance(ZERO)
    assert sim.state()['wind']==pytest.approx(expected,abs=1e-8)
    actual=[sim.f['atmosphere/total-wind-'+axis+'-fps']*FT for axis in ('north','east','down')]
    assert actual==pytest.approx(expected,abs=1e-8)


def test_crosswind_drift():
    def travel(angle):
        sim=Simulation('aeroscout_s2','cruise',{'wind':3,'direction':angle})
        for _ in range(2160):
            sim.advance(ZERO)
        return sim.state()['pos'][0]
    assert travel(90)<-30 and travel(270)>30


def test_hot_high_density_and_height():
    high=Simulation('aeroscout_s2','manual',{'elevation':1800,'temperature':34})
    calm=Simulation('aeroscout_s2')
    for _ in range(120):
        high.advance(ZERO)
        calm.advance(ZERO)
    assert high.state()['wow']
    assert high.state()['alt_m']==pytest.approx(calm.state()['alt_m'],abs=.001)
    assert high.state()['temperature']==pytest.approx(34,abs=.08)
    assert high.f['position/h-sl-ft']*FT==pytest.approx(1800+high.state()['alt_m'],abs=.02)
    assert .9 < high.state()['density'] < calm.state()['density']-.2


def test_gust_and_vertical_turbulence():
    c=settings({'wind':2,'gust':2})
    assert wind_at(c,math.pi/1.64)[0]==pytest.approx(-4)
    c['turbulence']=1.
    sim=Simulation('aeroscout_s2','cruise',c)
    for _ in range(60):
        sim.advance(ZERO)
    v=wind_at(c,59/120)
    assert abs(v[2])>.05
    assert sim.f['atmosphere/total-wind-down-fps']*FT==pytest.approx(v[2],abs=1e-8)


def test_induced_drag_near_ground():
    assert drag_factor(10,1,.2,1,1,1)==1
    assert drag_factor(0,1,.2,1,1,0)==1
    outcomes=[]
    for enabled in [True,False]:
        sim=Simulation('aeroscout_s2','takeoff',{'ground_effect':enabled})
        factors=[]
        for _ in range(720):
            sim.advance(ZERO)
            factors.append(sim.ge)
        assert sim.state()['alt_m']>10
        assert (.6<=min(factors)<.99) if enabled else min(factors)==1
        assert sim.ge==1
        outcomes.append(sim.state()['pos'][2])
    assert abs(outcomes[0]-outcomes[1])>.001


def test_obstacle_geometry_and_collision_hold(monkeypatch):
    objs=FIELD['objects']
    assert impact(36,3,-21,0,0,0,1,objs)=='Hangar'
    assert impact(36,9,-21,0,0,0,1,objs)==''
    assert impact(9.54,3,-9,0,0,0,1.095,objs)=='Windsock'
    assert impact(0,.14,0,0,0,0,2.79,objs)==''
    assert impact(500,50,0,0,0,0,1,objs)=='Field boundary'
    sim=Simulation('aeroscout_s2')
    monkeypatch.setitem(FIELD,'objects',[dict(x=0,z=0,height=2,w=1,d=1,name='Test wall')])
    sim.advance(ZERO)
    old=sim.state()
    assert old['done'] and old['collision']=='Test wall'
    sim.advance((0.,0.,0.,1.))
    assert sim.state()==old


@pytest.mark.parametrize("invalid",[{"wind":-1},{"temperature":float('nan')},{"elevation":5000},{"gust":True},{"ground_effect":"false"}])
def test_invalid_conditions(invalid):
    with pytest.raises(ValueError):
        settings(invalid)


def test_hard_landing_stops_but_reference_touchdown_rolls():
    dropped = Simulation("aeroscout_s2")
    dropped.f["ic/h-agl-ft"] = 2 / FT
    dropped.f["ic/vd-fps"] = 4.2 / FT
    assert dropped.f.run_ic()
    for _ in range(120):
        dropped.advance(ZERO)
    assert dropped.done and dropped.collision == "Hard landing"
    assert dropped.step < 120
    normal = Simulation("aeroscout_s2", "landing")
    for _ in range(720):
        normal.advance(ZERO)
    assert normal.state()["wow"] and not normal.done
