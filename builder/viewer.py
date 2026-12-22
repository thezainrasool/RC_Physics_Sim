"""Self-contained inspection view of the exported GLB with no external resources."""

import json
from base64 import b64encode


def generate(path, p, m):
    name = p["name"]
    data = b64encode((path / (name + ".glb")).read_bytes()).decode("ascii")
    stats = dict(
        span=m["span"],
        mass=m["mass"],
        mac=m["fraction_mac"],
        length=p["fuselage"]["length"],
        nose=p["fuselage"]["nose_position"],
    )
    html = (
        TEMPLATE.replace("@title", name.replace("_", " ").title())
        .replace("@info", json.dumps(stats))
        .replace("@data", data)
    )
    (path / "inspect.html").write_text(html, encoding="utf8")


TEMPLATE = r"""<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>@title · Aircraft inspector</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#f6f7f6;font:15px system-ui;color:#182e3c}
main{display:grid;grid-template-columns:1fr 310px;min-height:100dvh}section{position:relative;background:radial-gradient(ellipse at 50% 30%,#f9fbfc,#b6c9d4)}
canvas{width:100%;height:100%;position:absolute;touch-action:none;cursor:grab}
canvas:active{cursor:grabbing}aside{padding:34px 26px;background:white;box-shadow:0 0 50px #24374715;z-index:1}
h1{font-size:29px;letter-spacing:-1px;margin:8px 0 20px}small{letter-spacing:1.8px;font-weight:700;color:#147570}
dl,label{display:flex;justify-content:space-between;margin:14px 0 3px}dd,output{font-variant-numeric:tabular-nums;font-weight:600}
hr{margin:28px 0;border:0;border-top:1px solid #d8e2e6}button{color:#193043;background:white;border:1px solid #c8d4dc;border-radius:7px;padding:9px 13px;font-size:14px;cursor:pointer}button:hover,button[aria-pressed=true]{background:#193043;color:white}
nav,footer{position:absolute;left:24px;top:22px;display:flex;gap:5px}footer{top:auto;bottom:18px;font-size:13px}
input{accent-color:#137771;width:100%;margin:8px 0 10px}p{font-size:13px;line-height:1.6;color:#516978}
@media(max-width:780px){main{display:block}section{height:55vh}aside{padding:20px}nav,footer{left:10px}button{padding:8px 10px}}
</style>
<main><section><canvas></canvas>
<nav><button onclick="view(-.6,.51)">Orbit</button><button onclick="view(0,1.5708)">Top</button><button onclick="view(0,0)">Side</button><button onclick="view(-1.5708,0)">Front</button></nav>
<footer>Drag to rotate · Scroll to zoom</footer></section>
<aside><small>RC &nbsp; / &nbsp; MODEL INSPECTOR</small><h1>@title</h1>
<div id="stats"></div><hr><small>CONTROL SURFACES</small><div id="inputs"></div><br>
<button id="spin" aria-pressed="false">Spin propeller</button> <button id="reset">Reset</button>
<p>Deflections are shown in degrees. The propeller turns slowly for inspection. This view displays the generated mesh without running flight physics.</p>
</aside></main>
<script>
const c=document.querySelector('canvas'),gl=c.getContext('webgl2',{antialias:true}),info=@info;
if(!gl){document.querySelector('footer').textContent='Enable WebGL 2 in your browser to see the aircraft.';throw Error('WebGL2 unavailable')}
for(const [key,val] of [['Wingspan',Math.round(info.span*1000)+' mm'],['Total mass',Math.round(info.mass*1000)+' g'],['CG',(info.mac*100).toFixed(1)+'% MAC']]){
 document.querySelector('#stats').innerHTML+='<dl><dt>'+key+'</dt><dd>'+val+'</dd></dl>'}
const bytes=Uint8Array.from(atob('@data'),v=>v.charCodeAt(0)),size=new DataView(bytes.buffer).getUint32(12,true)
const scene=JSON.parse(new TextDecoder().decode(bytes.subarray(20,20+size)))
const program=gl.createProgram()
function shader(type,src){const s=gl.createShader(type);gl.shaderSource(s,'#version 300 es\n'+src);gl.compileShader(s)
if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(s));gl.attachShader(program,s)}
shader(gl.VERTEX_SHADER,`
layout(location=0)in vec3 pos;layout(location=1)in vec3 normal;layout(location=2)in vec4 color;
uniform vec3 axis,origin,center,right,up,eye,scale;uniform float angle;
out vec3 n,col;
vec3 turn(vec3 v){return v*cos(angle)+cross(axis,v)*sin(angle)+axis*dot(axis,v)*(1.-cos(angle));}
void main(){vec3 p=turn(pos)+origin-center;n=turn(normal);col=color.rgb;
gl_Position=vec4(scale*vec3(dot(p,right),dot(p,up),-dot(p,eye)),1.);}`)
shader(gl.FRAGMENT_SHADER,`
precision highp float;in vec3 n,col;out vec4 frag;uniform vec3 eye;
void main(){vec3 N=normalize(n),L=normalize(vec3(-.5,-.6,1.));
float light=.46+.56*max(0.,dot(L,N))+.17*N.z+.13*max(0.,dot(N,eye));
float spec=.115*pow(max(0.,dot(normalize(eye+L),N)),35.);
frag=vec4(pow(col*light+spec,vec3(.4545)),1.);}`)
gl.linkProgram(program);if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program))
gl.useProgram(program);gl.enable(gl.DEPTH_TEST)
const uni=k=>gl.getUniformLocation(program,k),set=(k,v)=>gl.uniform3fv(uni(k),v)
function buffer(index,target){
 const a=scene.accessors[index],v=scene.bufferViews[a.bufferView],off=28+size+(v.byteOffset||0)+(a.byteOffset||0)
 gl.bindBuffer(target,gl.createBuffer());gl.bufferData(target,bytes.subarray(off,off+v.byteLength),gl.STATIC_DRAW);return a}
const parts=[]
for(const node of scene.nodes.filter(n=>n.mesh!==undefined)){
 const vao=gl.createVertexArray();gl.bindVertexArray(vao)
 const prim=scene.meshes[node.mesh].primitives[0]
 ;['POSITION','NORMAL','COLOR_0'].forEach((k,i)=>{const a=buffer(prim.attributes[k],gl.ARRAY_BUFFER)
 gl.enableVertexAttribArray(i);gl.vertexAttribPointer(i,i===2?4:3,a.componentType,!!a.normalized,0,0)})
 const indices=buffer(prim.indices,gl.ELEMENT_ARRAY_BUFFER)
 parts.push({name:node.name,vao,indices,...node.extras})}
const sliders={}
for(let [id,title] of [['aileron_L','Ailerons'],['elevator','Elevator'],['rudder','Rudder']]){
 const max=parts.find(p=>p.name===id).max_deg
 const div=document.createElement('div');div.innerHTML='<label for="'+id+'">'+title+'<output>0°</output></label><input type="range" id="'+id+'" min="'+(-max)+'" max="'+max+'" value="0" step="0.1">'
 document.querySelector('#inputs').append(div)
 const el=sliders[id]=div.querySelector('input');el.oninput=()=>{div.querySelector('output').value=el.value+'°';draw()}}
let yaw=-.6,pitch=.51,zoom=1,spinning=false,angle=0,last=0
function view(y,p){yaw=y;pitch=p;zoom=1;draw()}
function draw(){
 const d=Math.min(2,devicePixelRatio),w=Math.round(c.clientWidth*d),h=Math.round(c.clientHeight*d)
 if(c.width!==w||c.height!==h){c.width=w;c.height=h}
 gl.viewport(0,0,w,h);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT)
 const a=Math.sin(yaw),b=Math.cos(yaw),u=Math.sin(pitch),v=Math.cos(pitch)
 set('right',[b,a,0]);set('up',[-a*u,b*u,v]);set('eye',[a*v,-b*v,u])
 const span=Math.max(info.span,info.length),s=1.65*zoom*Math.min(w,h)/span
 set('scale',[s/w,s/h,.8/span]);set('center',[info.nose[0]+.46*info.length,info.nose[1],info.nose[2]+.02*span])
 for(const p of parts){
 set('axis',p.axis||[1,0,0]);set('origin',p.origin||[0,0,0])
 const value=p.name==='aileron_R'?-sliders.aileron_L.value:p.name==='elevator_R'?sliders.elevator.value:sliders[p.name]?.value||0
 gl.uniform1f(uni('angle'),p.name==='propeller'?angle:value*Math.PI/180)
 gl.bindVertexArray(p.vao);gl.drawElements(gl.TRIANGLES,p.indices.count,p.indices.componentType,0)}}
c.onpointerdown=e=>c.setPointerCapture(e.pointerId)
c.onpointermove=e=>{if(c.hasPointerCapture(e.pointerId)){yaw-=.009*e.movementX;pitch=Math.max(-1.57,Math.min(1.57,pitch+.009*e.movementY));draw()}}
c.onwheel=e=>{e.preventDefault();zoom=Math.max(.5,Math.min(5,zoom*Math.exp(-e.deltaY*.001)));draw()}
function tick(t){if(!spinning)return;angle+=(t-last)*.004;last=t;draw();requestAnimationFrame(tick)}
const spin=document.querySelector('#spin')
spin.onclick=()=>{spinning=!spinning;spin.setAttribute('aria-pressed',spinning);spin.textContent=spinning?'Stop propeller':'Spin propeller';if(spinning){last=performance.now();requestAnimationFrame(tick)}}
document.querySelector('#reset').onclick=()=>{if(spinning)spin.click();angle=0;for(const el of Object.values(sliders)){el.value=0;el.oninput()}view(-.6,.51)}
window.onresize=draw;draw()
</script></html>"""
