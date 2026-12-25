const canvas=document.querySelector('canvas'), c=canvas.getContext('2d')
c.scale(2,2)
c.textAlign='center'
c.textBaseline='middle'
c.lineJoin=c.lineCap='round'
const art=new Image(), birds=new Image()
art.src='worlds.png'
birds.src='penguins.png'
const regions=['눈꽃 마을','수정 동굴','온천 계곡']
const lessons=['눈더미에 닿으면 한 번 멈춰요','수정 거울에서 직각으로 꺾여요','물줄기를 타고 건너가서 계속 미끄러져요']
const navy='#103668', gold='#ffca3a', white='#fff'
let screen='home', stage=0, level, pos, used, historyMoves, motion, won, impact, t=0
let buttons=[], particles=[], press, sound=true, audio, selected=-1, pet=-1, jump=0
let best={}
try {best=JSON.parse(localStorage.getItem('iceIslandV1'))||{}} catch {}
const rating=extra=>extra===0?3:extra<=5?2:1
const rank=i=>!best[i]?0:rating(best[i]-levels[i].par)
const stars=()=>levels.reduce((sum,_,i)=>sum+rank(i),0)
const number=i=>(1+Math.floor(i/2))+'-'+(i%2+1)
function tone(freq,end,duration=.1,delay=0){
  if(!sound||!audio)return
  const o=audio.createOscillator(),g=audio.createGain(),a=audio.currentTime+delay
  o.type='sine'
  o.frequency.setValueAtTime(freq,a)
  o.frequency.exponentialRampToValueAtTime(end,a+duration)
  g.gain.setValueAtTime(.09,a)
  g.gain.exponentialRampToValueAtTime(.0001,a+duration)
  o.connect(g).connect(audio.destination)
  o.start(a);o.stop(a+duration)
}
function gradient(y,h,...colors){
  const g=c.createLinearGradient(0,y,0,y+h)
  colors.forEach((s,i)=>g.addColorStop(i/(colors.length-1),s))
  return g
}
function fill(color,stroke,width){
  c.fillStyle=color;c.fill()
  if(stroke){c.strokeStyle=stroke;c.lineWidth=width;c.stroke()}
}
function box(x,y,w,h,r,color,stroke,width=2){
  c.beginPath();c.roundRect(x,y,w,h,r);fill(color,stroke,width)
}
function oval(x,y,w,h,color,stroke,width=2){
  c.beginPath();c.ellipse(x,y,w,h,0,0,7);fill(color,stroke,width)
}
function line(points,color,width){
  c.beginPath()
  points.forEach(([x,y],i)=>i?c.lineTo(x,y):c.moveTo(x,y))
  c.strokeStyle=color;c.lineWidth=width;c.stroke()
}
function label(s,x,y,size,color=white,border=0){
  c.font=size+'px Jua, sans-serif'
  if(border){c.lineWidth=border;c.strokeStyle=navy;c.strokeText(s,x,y+1)}
  c.fillStyle=color;c.fillText(s,x,y)
}
function button(x,y,w,h,title,action,primary=false,size=19){
  buttons.push({x,y,w,h,action})
  const down=press?.button?.action && press.button.x===x && press.button.y===y
  const top=y+(down?4:0)
  box(x,y+6,w,h,h*.45,'#0b275762')
  box(x,y+4,w,h,h*.45,primary?'#c56818':'#4181b1',navy)
  box(x,top,w,h,h*.45,gradient(top,h,...(primary?['#fff4a1','#ffce39','#ffac24']:['#fff','#ddf6ff'])),navy)
  box(x+3,top+3,w-6,h-6,h*.4,'#ffffff00','#ffffff95')
  label(title,x+w/2,top+h/2+1,size,primary?'#643914':navy)
}
function bg(i){
  const w=art.width/4
  c.drawImage(art,w*i+3,0,w-6,art.height,0,0,420,840)
}
function penguin(i,x,y,w,angle=0,squash=0){
  oval(x,y-2,w*.36,w*.085,'#17478142')
  c.save();c.translate(x,y);c.rotate(angle)
  const h=w*(1+.022*Math.sin(t*4+i)-squash)
  w*=1+squash*.6
  c.drawImage(birds,birds.width*i/3,0,birds.width/3,birds.height,-w/2,-h,w,h)
  c.restore()
}
function burst(x,y,n,color=white){
  for(let j=0;j<n;j++){
    const a=Math.random()*6.28,v=40+Math.random()*180
    particles.push({x,y,vx:v*Math.cos(a),vy:v*Math.sin(a)-85,start:t,color:j%2?color:white})
  }
}
function home(){
  bg(0)
  label('펭귄 섬',210,72,43,white,8)
  const count=Object.keys(best).length
  box(18,24,86,36,18,'#103668dd')
  label('★ '+stars()+' / 18',61,43,16,gold)
  button(338,22,65,36,sound?'소리 켬':'소리 끔',()=>sound=!sound,false,14)
  const spots=[[195,411,115],[299,365,77],[97,387,75],[149,323,54],[258,457,60],[88,451,57],[215,327,51]]
  spots.slice(0,count+1).sort((a,b)=>a[1]-b[1]).forEach(p=>{
    const i=spots.indexOf(p), [px,y,w]=p, x=px+8*Math.sin(i+t*.8)
    const hop=i===pet?Math.max(0,1-(t-jump)*2):0
    penguin(i?1+(i-1)%2:0,x,y-34*Math.sin(hop*Math.PI),w,.055*Math.sin(t*3+i)+hop*.23)
    buttons.push({x:x-w/2,y:y-w,w,h:w,action:()=>{pet=i;jump=t;burst(x,y-w*.8,12,gold);tone(640,1200)}})
  })
  box(53,555,314,79,25,'#09355bd9','#adfaff99')
  label('구조한 친구   '+count+' / 6',210,581,22,gold)
  label(stars()===18?'별을 모두 모았어요!':count===6?'모두 돌아왔어요! 별 18개에 도전해요':'새 빙판을 깨면 아기 펭귄이 이사 와요',210,610,16)
  const next=levels.findIndex((_,i)=>!best[i])
  button(55,660,310,65,next<0?'별 모으기  ›':'모험 '+(count?'계속하기':'시작하기')+'   ›',()=>next<0?go('map'):start(next),true,26)
  button(107,751,206,47,'모험 지도',()=>go('map'))
}
function go(s){
  screen=s;particles=[];motion=null;selected=-1;press=null
}
function map(){
  bg(1)
  box(0,0,420,840,0,'#06325760')
  label('모험 지도',210,61,35,white,7)
  button(18,34,75,42,'섬으로',()=>go('home'),false,16)
  label('★ '+stars()+'/18',354,57,18,gold,4)
  regions.forEach((name,k)=>{
    const y=116+228*k
    c.save();c.beginPath();c.roundRect(18,y,384,208,26);c.clip()
    c.drawImage(art,(k+1)*art.width/4+4,k===2?50:0,art.width/4-8,255,18,y,384,208)
    box(18,y,384,208,0,gradient(y,208,'#00104111','#00104180'))
    c.restore()
    box(18,y,384,208,26,'transparent','#ffffffdb',3)
    label(name,210,y+37,26,white,6)
    c.setLineDash([3,11]);line([[115,y+117],[294,y+99]],white,5);c.setLineDash([])
    for(let j=0;j<2;j++){
      const i=k*2+j,x=111+j*190,h=y+117-j*18
      button(x-40,h-27,80,54,number(i),()=>start(i),!best[i],23)
      label('★'.repeat(rank(i))+'☆'.repeat(3-rank(i)),x,h+52,19,gold,4)
    }
  })
}
function start(i){
  go('play');stage=i;level=levels[i];pos=level.start;used=false
  historyMoves=[];won=impact=0
}
function point(p){
  const row=Math.floor(p/6)
  return [210+(p%6-2.5)*(58+row*1.4),279+row*53]
}
function route(d){
  const path=glide(level,pos,d,used)
  return level.kind===1&&path.at(-1)===level.special?[]:path
}
function move(d){
  if(motion||won)return
  const path=route(d)
  if(!path.length){tone(130,70);return}
  historyMoves.push({pos,used})
  motion={path:[pos,...path],start:t,step:0,dir:d}
  tone(290,820,.2)
}
function undo(){
  if(!historyMoves.length)return
  const old=historyMoves.pop()
  pos=old.pos;used=old.used;won=impact=0;motion=null;particles=[]
}
function slide(){
  if(!motion)return [...point(pos),0]
  const m=motion, last=m.path.length-1
  const f=Math.min(1,(t-m.start)/(.14+last*.073)),u=(.5-.5*Math.cos(f*Math.PI))*last
  while(m.step<Math.floor(u)){
    const p=m.path[++m.step]
    if(p===level.special){
      used=true;burst(...point(p),16,'#ffe484');tone(870,1480)
    }
  }
  if(f===1){
    pos=m.path[last];motion=null;impact=t
    const win=pos===level.goal
    burst(...point(pos),win?60:14,win?gold:'#7be8ff')
    navigator.vibrate?.(win?[18,40,25]:10)
    tone(290,90,.13)
    if(win){
      won=t
      best[stage]=Math.min(best[stage]||Infinity,historyMoves.length)
      try{localStorage.setItem('iceIslandV1',JSON.stringify(best))}catch{}
      ;[523,659,784,1047].forEach((n,i)=>tone(n,n*1.04,.32,i*.085))
    }
    return [...point(pos),0]
  }
  const a=m.path[m.step],b=m.path[m.step+1],q=u-m.step
  const [x,y]=point(a),[X,Y]=point(b)
  const lift=level.kind===2&&a===level.special?Math.sin(q*Math.PI)*85:0
  const px=x+(X-x)*q, py=y+(Y-y)*q-lift
  const trail=m.path.slice(0,m.step+1).map(point).concat([[px,py]])
  line(trail,'#ffffff60',14)
  line(trail,'#ffffffcf',4)
  return [px,py,Math.sign(X-x)*.24]
}
const palettes=[
  ['#dfffff','#8dddfa','#319ccb','#125183','#357cb0'],
  ['#f7eeff','#c6b4ff','#9678e3','#452887','#7553b3'],
  ['#fffaea','#91eee5','#29b2ba','#155775','#289495']
]
function ice(){
  const [light,mid,edge,dark]=palettes[level.kind]
  for(let i=35;i>=0;i--){
    const [x,y]=point(i),w=58+Math.floor(i/6)*1.4
    box(x-w/2,y-24,w,73,9,gradient(y,49,mid,edge,dark),dark,1)
    if(i>=30){
      line([[x-w*.32,y+28],[x-w*.32,y+40]],'#ffffff77',3)
      oval(x+9,y+38,2,3,'#ffffff88')
    }
  }
  for(let i=0;i<36;i++){
    const [x,y]=point(i),w=58+Math.floor(i/6)*1.4
    box(x-w/2,y-27,w,54,6,gradient(y-27,54,light,mid),edge,1)
    box(x-w/2+1,y-26,w-2,51,5,'#ffffff13','#ffffffad',1.6)
    line([[x-19,y-8],[x-10,y-17]],'#ffffff6b',3)
    oval(x+14,y+12,2,2,'#ffffff85')
  }
}
function obstacle(p){
  const [x,y]=point(p),[light,mid,edge,dark,base]=palettes[level.kind]
  oval(x+3,y+13,31,13,'#11357855')
  box(x-26,y-29,52,50,9,gradient(y-15,36,edge,base,dark),dark)
  box(x-26,y-37,52,39,10,gradient(y-37,39,light,edge),white,2)
  line([[x-20,y-19],[x-18,y-30],[x+5,y-30]],white,4)
  line([[x-16,y+5],[x-16,y+14]],'#ffffff99',3)
  label('❄',x,y-15,21,white)
}
function feature(){
  const [x,y]=point(level.special)
  if(level.kind===0&&!used){
    oval(x,y+9,26,12,'#477aba77')
    for(const [dx,dy,r] of [[-13,2,12],[12,0,14],[0,-6,17]])
      oval(x+dx,y+dy,r,r,gradient(y-16,34,white,'#effaff','#a3d3ff'))
    label('✦',x+14,y-17,18,gold,2)
  }
  if(level.kind===1){
    line([[x-17,y+18],[x+18,y-17]],'#54298b',18)
    line([[x-17,y+13],[x+18,y-22]],'#fa71ed',15)
    line([[x-17,y+10],[x+18,y-25]],white,5)
    label('✦',x+12,y-25,21)
  }
  if(level.kind===2){
    for(const p of [level.special,level.spring]){
      const [a,b]=point(p)
      oval(a,b,24,15,'#147692','#ff9848',5)
      for(let i=0;i<5;i++){
        const v=(t*1.5+i*.21)%1
        oval(a+Math.sin(i*4)*12,b-v*35,4,6,'#ffffffb0')
      }
      label(p===level.special?'도약':'착지',a,b,15,white,3)
    }
  }
}
function guides(){
  if(motion||won)return
  for(let d=0;d<4;d++){
    const path=route(d)
    if(!path.length)continue
    const active=selected===d
    if(selected!==-1&&!active)continue
    c.setLineDash(active?[]:[3,10])
    const pts=[pos,...path].map(point)
    line(pts,active?'#ffb416':'#1064a478',active?6:4)
    c.setLineDash([])
    const [x,y]=pts.at(-1)
    if(path.at(-1)!==level.goal && (path.at(-1)!==level.special||used||active)){
      oval(x,y,10,8,active?gold:'#ffffffcc','#2979a3')
      if(active)penguin(0,x,y+13,38)
    }
  }
}
function play(){
  bg(level.kind+1)
  button(16,25,74,42,'지도',()=>go('map'),false,17)
  button(329,25,74,42,'내 섬',()=>go('home'),false,17)
  label(regions[level.kind],210,43,30,white,6)
  box(164,71,92,30,15,'#103668da')
  label('스테이지 '+number(stage),210,87,14)
  box(90,168,240,44,22,'#092c59da','#ffffff88')
  label('이동  '+historyMoves.length+'수',151,191,19)
  label('★ 최단  '+level.par+'수',265,191,19,gold)
  const dt=t-impact
  c.save()
  if(dt<.12)c.translate(0,3*Math.sin(dt*60))
  oval(210,563,190,36,'#0c286153')
  ice()
  const [gx,gy]=point(level.goal)
  oval(gx,gy,27,19,'#fda42c',white,3)
  oval(gx,gy,22,15,'#10346b','#ffe873',3)
  label('♥',gx,gy+Math.sin(t*4)*2,22,'#ff5872',2)
  label('✦',gx+20,gy-18,15+5*Math.sin(t*5),'#fff68a')
  level.rocks.forEach(obstacle)
  feature();guides()
  const [x,y,a]=slide()
  if(motion){
    for(let i=0;i<4;i++)oval(x+Math.sin(i*6+t*22)*24,y+13+i*2,2,2,white)
  }
  penguin(0,x,y+17-(won?Math.abs(Math.sin((t-won)*6))*33:0),52,a,
    dt<.22?.24*Math.sin(dt*27)*(1-dt/.22):motion?.1:0)
  c.restore()
  box(25,629,370,84,24,'#0a2b54e8','#ffffff88')
  label(lessons[level.kind],210,655,19,'#ffe889')
  label('밀거나 점선을 눌러 하트 위에 멈춰요',210,688,17)
  button(25,742,175,54,'되돌리기',undo)
  button(220,742,175,54,'처음부터',()=>start(stage))
  if(won){
    buttons=[]
    if(t-won<.57)return
    box(0,0,420,840,0,'#07153e94')
    box(37,225,346,383,31,gradient(225,383,white,'#cbf1ff'),white,4)
    penguin(stage%2+1,210,262,106)
    const extra=historyMoves.length-level.par,n=rating(extra)
    label(extra?'탈출 성공!':'최단 경로 성공!',210,301,31,navy)
    label('★'.repeat(n)+'☆'.repeat(3-n),210,360,46,gold,5)
    label(historyMoves.length+'수로 탈출   ·   최단 '+level.par+'수',210,410,20,navy)
    label('섬에서 만날 친구가 '+Object.keys(best).length+'마리예요',210,447,17,navy)
    button(64,475,292,49,stage===5?'섬으로 돌아가기':'다음 빙판  ›',()=>stage===5?go('home'):start(stage+1),true,22)
    button(64,542,138,42,'다시 도전',()=>start(stage),false,17)
    button(218,542,138,42,stage===5?'지도':'내 섬',()=>go(stage===5?'map':'home'),false,17)
  }
}
function frame(ms){
  t=ms/1000;buttons=[]
  if(screen==='home')home()
  else if(screen==='map')map()
  else play()
  for(let i=0;i<36;i++){
    const x=(i*137+10*Math.sin(t+i))%420,y=(i*47+t*(10+i%6*4))%840
    if(screen!=='play'||y<210||y>610)oval(x,y,1+i%3,1+i%3,'#ffffff85')
  }
  particles=particles.filter(p=>t-p.start<.55)
  for(const p of particles){
    const age=t-p.start
    oval(p.x+p.vx*age,p.y+p.vy*age+360*age*age,4-age*6,4-age*6,p.color)
  }
  requestAnimationFrame(frame)
}
function coords(e){
  const r=canvas.getBoundingClientRect()
  return [(e.clientX-r.left)*420/r.width,(e.clientY-r.top)*840/r.height]
}
function direction(e){
  const [x,y]=coords(e),dx=x-press.x,dy=y-press.y
  if(Math.hypot(dx,dy)<15)return -1
  return Math.abs(dx)>Math.abs(dy)?dx>0?0:2:dy>0?1:3
}
canvas.onpointerdown=e=>{
  if(press)return
  canvas.setPointerCapture(e.pointerId)
  if(window.AudioContext){audio??=new AudioContext();audio.resume()}
  const [x,y]=coords(e)
  const button=buttons.find(b=>x>=b.x&&x<=b.x+b.w&&y>=b.y&&y<=b.y+b.h)
  press={x,y,button,id:e.pointerId}
}
canvas.onpointermove=e=>{
  if(press?.id===e.pointerId&&!press.button)selected=direction(e)
}
canvas.onpointercancel=()=>{press=null;selected=-1}
canvas.onpointerup=e=>{
  if(press?.id!==e.pointerId)return
  const {x,y,button}=press
  const d=direction(e)
  press=null;selected=-1
  if(button){
    if(d<0 && buttons.some(b=>b.action===button.action || (b.x===button.x && b.y===button.y))){button.action();tone(480,680)}
  }else if(screen==='play'&&!won&&!motion){
    if(d>=0)return move(d)
    for(let k=0;k<4;k++){
      if(route(k).some(p=>{
        const [a,b]=point(p)
        return Math.abs(a-x)<29&&Math.abs(b-y)<26
      }))return move(k)
    }
  }
}
window.onkeydown=e=>{
  if(screen!=='play'||e.repeat)return
  const d=['ArrowRight','ArrowDown','ArrowLeft','ArrowUp'].indexOf(e.key)
  if(d>=0)move(d)
  if(e.key==='z'&&!won)undo()
}
Promise.all([art.decode(),birds.decode(),document.fonts.load('20px Jua')]).then(()=>requestAnimationFrame(frame))
