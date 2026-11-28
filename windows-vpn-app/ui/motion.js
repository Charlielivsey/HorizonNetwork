'use strict';
// A damped spring, driven by pointer position and integrated in seconds. No app actions
// or IPC here: a drag can never connect or disconnect the VPN.
(()=>{
 const orb=document.getElementById('power'),menu=document.getElementById('workspace-menu');
 const reduced=matchMedia('(prefers-reduced-motion: reduce)');
 let x=0,y=0,vx=0,vy=0,tx=0,ty=0,last=0,frame=0,drag=null,moved=false,suppressClick=false;
 function reset(){if(drag)suppressClick=moved;cancelAnimationFrame(frame);frame=0;x=y=vx=vy=tx=ty=last=0;drag=null;orb.style.removeProperty('translate');orb.style.removeProperty('rotate');}
 function step(now){
  if(reduced.matches||document.hidden){reset();return;}
  const dt=Math.min(.025,Math.max(.001,last?(now-last)/1000:.016));last=now;
  vx+=(210*(tx-x)-15*vx)*dt;vy+=(210*(ty-y)-15*vy)*dt;
  x+=vx*dt;y+=vy*dt;
  orb.style.translate=x.toFixed(2)+'px '+y.toFixed(2)+'px';orb.style.rotate=(x*.15).toFixed(2)+'deg';
  if(Math.abs(x-tx)+Math.abs(y-ty)+Math.abs(vx)+Math.abs(vy)>.04)frame=requestAnimationFrame(step);else{frame=0;last=0;}
 }
 function animate(){if(!frame&&!reduced.matches)frame=requestAnimationFrame(step);}
 orb.addEventListener('pointerdown',e=>{if(reduced.matches||orb.disabled||e.button!==0)return;drag={id:e.pointerId,x:e.clientX,y:e.clientY};moved=false;suppressClick=false;orb.setPointerCapture(e.pointerId);});
 orb.addEventListener('pointermove',e=>{if(!drag||e.pointerId!==drag.id)return;const dx=e.clientX-drag.x,dy=e.clientY-drag.y;moved ||= Math.hypot(dx,dy)>6;tx=Math.max(-48,Math.min(48,dx*.45));ty=Math.max(-40,Math.min(40,dy*.45));animate();});
 function release(e){if(!drag||e.pointerId!==drag.id)return;suppressClick=moved;drag=null;tx=ty=0;animate();}
 orb.addEventListener('pointerup',release);orb.addEventListener('pointercancel',e=>{release(e);suppressClick=false;});
 // Capture prevents the normal button handler after dragging; keyboard activation is unaffected.
 orb.addEventListener('click',e=>{if(suppressClick&&e.detail!==0){e.preventDefault();e.stopImmediatePropagation();suppressClick=false;}},true);
 orb.addEventListener('lostpointercapture',()=>{drag=null;tx=ty=0;animate();});
 reduced.addEventListener('change',reset);document.addEventListener('visibilitychange',()=>{if(document.hidden)reset();});
 menu.addEventListener('click',()=>{const open=document.body.classList.toggle('navigation-open');menu.setAttribute('aria-expanded',String(open));document.querySelector('.side').inert=!open;});
 document.addEventListener('pointerdown',e=>{if(document.body.classList.contains('navigation-open')&&!e.target.closest('.side')&&!e.target.closest('#workspace-menu')){document.body.classList.remove('navigation-open');menu.setAttribute('aria-expanded','false');document.querySelector('.side').inert=true;}});
 document.addEventListener('keydown',e=>{if(e.key==='Escape'){document.body.classList.remove('navigation-open');menu.setAttribute('aria-expanded','false');document.querySelector('.side').inert=true;if(document.activeElement?.closest('.side'))menu.focus();reset();}});
})();
