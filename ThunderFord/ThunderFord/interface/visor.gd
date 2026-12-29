extends "res://interface/inspection.gd"
## Optic and third-person sight. All range marks take their direction from the camera.
const Impact=preload("res://forces/impact.gd")
const RANGE_TIPS:=["Сведи кольца · ","1 ББ  2 ОФ"," · После попадания ","Esc → X → «По целям»"," · ","H"," Скрыть"]
const DRIVE_TIPS:=["WASD"," Движение  ·  ","ПКМ"," Прицел  ·  ","ЛКМ"," Выстрел  ·  ","M"," Карта без паузы  ·  ","H"," Скрыть"]
const OPTIC_TIPS:=["Колесо"," Масштаб  ·  ","V"," Поправка  ·  ","C"," Удерживай для обзора  ·  ","ПКМ"," Выйти  ·  ","H"," Скрыть"]
const LOOK_TIPS:=["Отпусти ","C"," для наведения  ·  ","M"," Карта без паузы  ·  ","H"," Скрыть"]
const REPAIR_SPEED_LIMIT:=.24 # Vehicle.cooldown starts work below this speed.
var compact_score:=FontVariation.new()
var vignette:GradientTexture2D
var field_glass:GradientTexture2D

func _ready()->void:
	super._ready()
	compact_score.base_font=f
	compact_score.spacing_glyph=-1
	compact_score.variation_transform=Transform2D(Vector2(.91,0.),Vector2.DOWN,Vector2.ZERO)
	vignette=_gradient(PackedFloat32Array([.0,.31,.55,.74,.94,1.]),PackedColorArray([Color(0.,0.,0.,0.),Color(0.,0.,0.,0.),Color(.03,.02,.015,.044),Color(.05,.037,.024,.106),Color(.026,.026,.024,.195),Color(.019,.021,.018,.23)]))
	field_glass=_gradient(PackedFloat32Array([0.,.48,.69,.834,.911,.955,.964,1.]),PackedColorArray([Color(.14,.28,.2,.025),Color(.16,.26,.19,.037),Color(.07,.124,.084,.073),Color(.013,.035,.029,.17),Color(.02,.035,.03,.35),Color(.009,.018,.016,.67),Color(.012,.019,.018,.94),Color(.012,.019,.018,.97)]))

func _gradient(offsets:PackedFloat32Array,inks:PackedColorArray)->GradientTexture2D:
	var ramp:=Gradient.new()
	ramp.offsets=offsets
	ramp.colors=inks
	var pic:=GradientTexture2D.new()
	pic.gradient=ramp
	pic.width=768
	pic.height=768
	pic.fill=GradientTexture2D.FILL_RADIAL
	pic.fill_from=Vector2(.5,.5)
	pic.fill_to=Vector2(1.,.5)
	return pic

func _draw()->void:
	if not game or not game.ready_for_input:return
	begin_page()
	match game.screen:
		Mode.YARD:yard()
		Mode.SORTIE:
			if game.planning:battle_map()
			else:_instruments()
		Mode.BREAK:pause_menu()
		Mode.RESULT:record_card()
		Mode.OPTIONS:settings()
		Mode.KEYS:help_page()
		Mode.MECHANIC:inspection()
		Mode.BRIEF:battle_map()
		Mode.RECORD:career()
	if not game.prompt.is_empty():confirmation()
	if game.cfg.show_fps:
		block(width-107.,6.,101.,24.,Color(BLACK,.78))
		word(width-15.,23.,"%d FPS"%Engine.get_frames_per_second(),16,LIME,numeric,2)
	
func to_screen(p:Vector3)->Vector2:
	var cam:Camera3D=game.camera
	if cam.is_position_behind(p):return Vector2.INF
	return cam.unproject_position(p)*Vector2(width,height)/cam.get_viewport().get_visible_rect().size

func _heading_ticks(view:float)->void:
	var degrees:=fposmod(-rad_to_deg(view),360.)
	var k:=4.52
	var py:=32.
	var major:=[ "С","СВ","В","ЮВ","Ю","ЮЗ","З","СЗ" ]
	for i in range(floori(degrees/5.)-11,floori(degrees/5.)+13):
		var x:=mid.x+(i*5.-degrees)*k
		var d:=posmod(i*5,360)
		var a:=1.-smoothstep(148.,250.,absf(mid.x-x))
		var c:=Color(BONE,a)
		if d%15==0 and a>.42:
			var label:=str(d)
			if d%45==0:label=major[floori(d/45.)]
			word(x,py,label,15,BONE,numeric,1,true)
		var v:=Vector2(x,py+6.)
		stroke(v,v+Vector2(0.,9. if d%15==0 else 4.),Color(BLACK,.76*a),3.)
		stroke(v,v+Vector2(0.,9. if d%15==0 else 4.),c,1.2)
	var tip:=Vector2(mid.x,py+10.)
	poly(PackedVector2Array([tip,tip+Vector2(-4,8),tip+Vector2(4,8)]),GOLD)
	word(mid.x,py+34.,"%03d°"%posmod(roundi(degrees),360),15,GOLD,numeric,1,true)

func _bearing_arrow(p:Vector3,caption:String,ink:Color,side:=false)->void:
	var pos:=to_screen(p)
	var inner:=Rect2(116.,154.,width-232.,height-383.)
	var angle:float=atan2(-(p.x-game.camera.global_position.x),-(p.z-game.camera.global_position.z))
	var offset:=wrapf(angle-game.rig.pan,-PI,PI)
	var inside:=pos.is_finite() and inner.has_point(pos)
	if inside:
		pos.y=clampf(pos.y-39.,inner.position.y,inner.end.y)
		if absf(pos.x-mid.x)<100. and absf(pos.y-mid.y)<148.:
			pos.y=mid.y-137.
			if side:pos.x=mid.x+124.
	else:
		pos=Vector2(width-115. if offset<0 else 115.,mid.y-52.+(93. if side else 0.))
		var d:=Vector2.RIGHT*(1. if offset<0 else -1.)
		var tip:=pos+d*28.
		for signum in [-1.,1.]:stroke(tip,tip-d*11.+Vector2.UP*signum*8.,ink,2.5)
	diamond(pos,12.,Color(INK,.89))
	diamond(pos,12.,ink,false)
	word(pos.x,pos.y+5.,caption,14,ink,numeric,1)
	var dist:Vector3=game.units[0].pose.origin
	word(pos.x,pos.y-19.,"%d м"%roundi(dist.distance_to(p)),15,ink,numeric,1,true)
	
func _markers(optic:bool)->void:
	var state:Dictionary=game.stats
	var player:Dictionary=game.units[0]
	if not optic:
		if game.cfg.mission!=3 and player.p.distance_to(state.objective)>state.radius:
			var target:Vector2=state.objective
			_bearing_arrow(Vector3(target.x,game.land.height(target)+2.,target.y),str(state.step+1),GOLD)
		if game.chart.marker.is_finite() and game.chart.marker.distance_to(state.objective)>9.:
			var plot:Vector2=game.chart.marker
			_bearing_arrow(Vector3(plot.x,game.land.height(plot)+1.,plot.y),Sheet.cell(plot),TRACE,true)
	for u in game.units:
		if u.id==0 or not u.active or not u.live:continue
		if u.team==1 and (not u.seen or optic):continue
		var pos:=to_screen(u.pose.origin+Vector3.UP*3.79)
		if not pos.is_finite() or not page.grow(-81.).has_point(pos):continue
		if optic and pos.distance_to(mid)>height*.445:continue
		var own:bool=u.team==0
		var c:=friend if own else enemy
		var d:float=game.units[0].p.distance_to(u.p)
		if own:
			disk(pos,6.,INK)
			disk(pos,4.5,c)
			if not optic and pos.distance_to(mid)>109.:word(pos.x,pos.y-12.,"Ведомый",14,c,strong,1,true)
		elif pos.distance_to(mid)>31.:
			var r:=6. if d<200. else 4.5
			for j in [-1.,1.]:
				var end:Vector2=pos+Vector2(j*r,-r*.71)
				stroke(pos,end,INK,4.)
				stroke(pos,end,c,2.)
	if game.book.hit_age<2.57:
		var d:float=wrapf(game.rig.pan-game.book.hit_heading,-PI,PI)
		var a:=d-PI*.5
		var tint:=Color(FAULT,1.-smoothstep(.68,2.55,game.book.hit_age))
		ring(mid,133.,tint,3.,a-.19,a+.19)
		diamond(mid+Vector2.RIGHT.rotated(a)*133.,6.,tint)

func _lens_cover()->void:
	var r:=minf(height*.633,width*.48)
	var pane:=Rect2(mid-Vector2.ONE*r,Vector2.ONE*2.*r)
	if pane.position.x>0.:
		block(.0,0.,pane.position.x+1.,height,Color(.011,.02,.018,.965))
		block(pane.end.x-1.,0.,pane.position.x+1.,height,Color(.011,.02,.018,.965))
	if pane.position.y>0.:
		block(0.,.0,width,pane.position.y+1.,INK)
		block(0.,pane.end.y-1.,width,pane.position.y+1.,INK)
	draw_texture_rect(field_glass,pane,false)
	ring(mid,r*.956,Color(GOLD,.21),1.5)
	
func _cross_line(a:Vector2,b:Vector2,s:=1.)->void:
	stroke(a,b,Color(BONE,.59),s+1.35)
	stroke(a,b,Color(BLACK,.91),s)
	
func _glass_scale()->void:
	for side in [-1.,1.]:
		_cross_line(mid+Vector2(side*19.,0.),mid+Vector2(side*256.,0.))
		for i in range(1,13):
			var pos:=mid+Vector2(side*(23.+i*18.),0.)
			var length:=8. if i%3==0 else 4.
			_cross_line(pos-Vector2.UP*length,pos+Vector2.UP*length)
			if i%3==0:word(pos.x,pos.y-16.,str(i/3),13,BONE,numeric,1,true)
		_cross_line(mid+Vector2(0,-6.),mid+Vector2(6.*side,2.),1.5)
		_cross_line(mid+Vector2(10.*side,-4.),mid+Vector2(10.*side,4.))
	_cross_line(mid+Vector2(0.,22.),mid+Vector2(0.,173.))
	for j in range(1,8):
		var w:=9. if j%2==0 else 4.
		var dy:=25.+j*12.+j*j*1.08
		_cross_line(mid+Vector2(-w,dy),mid+Vector2(w,dy))
	_cross_line(mid+Vector2(0.,-31.),mid+Vector2(0.,-91.))
	disk(mid,1.91,Color("d65627"))

func _ally_in_sight()->bool:
	var rig=game.rig
	var origin:Vector3=rig.ray_origin
	for v in game.sim.vehicles:
		if v.id==0 or v.team!=0 or not v.active or not v.live:continue
		# Clip at cover, but don't clip a moving ally to its previous contact point.
		var reach:float=rig.LENGTH if rig.look_contact.get("victim",-1)==v.id else rig.distance+.01
		if not Impact.contact(v,origin,origin+rig.gaze*reach).is_empty():return true
	return false

func _sight(optic:bool)->void:
	var rig=game.rig
	var vehicle:Dictionary=game.units[0]
	var target:Dictionary=rig.look_contact
	var impact:Dictionary=rig.impact_pred
	var c:=Color(BONE,.9)
	if optic:_glass_scale()
	else:
		compass_cross(mid,16.,INK)
		compass_cross(mid,15.,BONE)
		disk(mid,1.69,BONE)
	var pos:=to_screen(rig.predicted)
	if rig.free or rig.easing>.01:
		word(mid.x,mid.y-85.,"СВОБОДНЫЙ ОБЗОР",15,GOLD,head,1,true)
		return
	if not pos.is_finite():
		pos=to_screen(rig.reticle_position)
	if pos.is_finite():
		var edge:=Rect2(Vector2(109.,125.),Vector2(width-218.,height-274.))
		var limited:=at_edge(edge,pos)
		var rad:=clampf(8.+rig.drift*height/(2.*tan(deg_to_rad(game.camera.fov*.5))),9.,39.)
		if not optic:rad=maxf(12.,rad)
		var tint:=LIME if vehicle.ready else GOLD
		if vehicle.stun>.01 or vehicle.fixing or vehicle.crew[1]<0 or vehicle.faults.has("gun") or vehicle.faults.has("breech"):tint=FAULT
		if not edge.has_point(pos):
			diamond(limited,8.,Color(INK,.7))
			diamond(limited,8.,tint,false)
		else:
			ring(pos,rad,Color(INK,.68),3.2)
			ring(pos,rad,tint,1.33)
			if vehicle.loading>.001:
				var u:=1.-clampf(vehicle.loading/maxf(.1,vehicle.cycle),0.,1.)
				ring(pos,rad+3.,GOLD,2.25,-PI*.5,-PI*.5+TAU*u)
			if not optic:disk(pos,1.7,tint)
	var dist:=int(roundf(rig.distance))
	var range_label:="—" if dist>930 or target.get("kind","")=="" else ("%d м"%dist)
	if target.get("kind","")=="smoke":range_label="Дым"
	if optic:
		word(mid.x+47.,mid.y+59.,range_label,19,BONE,numeric,0,true)
		var sel:="АВТО" if rig.range_auto else "%d м"%roundi(rig.zero)
		word(mid.x-47.,mid.y+59.,sel,16,GOLD,numeric,2,true)
		var mag:float=rig.magnification()
		word(mid.x,mid.y-124.,"× %.1f"%mag,15,BONE,numeric,1,true)
	else:
		word(mid.x+38.,mid.y+35.,range_label,16,c,numeric,0,true)
	if vehicle.loading>0.:word(mid.x-38.,mid.y+(82. if optic else 35.),"%.1f с"%vehicle.loading,16,GOLD,numeric,2,true)
	if _ally_in_sight():
		var warning:="СОЮЗНИК В ПРИЦЕЛЕ"
		var w:=measure(warning,16,head)+24.
		block(mid.x-w*.5,mid.y-116.,w,25.,Color(INK,.9))
		rule(mid.x-w*.5,mid.y-116.,w,friend)
		word(mid.x,mid.y-98.,warning,16,friend,head,1)
	var obstacle:bool=impact.get("kind","") in ["stone","metal","wood","glass"]
	var close_range:float=impact.get("distance",999.)
	if obstacle and close_range<45. and close_range+14.<rig.distance and impact.get("victim",-1)==-1 and absf(angle_difference(vehicle.yaw+vehicle.turn,rig.target_angles.x))<.017:
		word(mid.x,mid.y+104.,"На пути преграда",15,GOLD,strong,1,true)
	if rig.flash_t>0.:
		var a:float=rig.flash_t/.145*.177
		block(0.,0.,width,height,Color(1.,.8,.52,a))
		
func _range_progress(s:Dictionary,x:float,y:float)->void:
	var limit:=minf(454.,mid.x-282.-x)
	var score:="%s %d / %s %d"%[HIT_LABEL,s.hits,KILL_LABEL,s.kills]
	var face:Font=compact_score if measure(score,14,strong)>limit else strong
	word(x,y,score,17,GOLD,face,0,true,limit)
	if not game.cfg.hints:return
	var next:="ПКМ   Выйти    ·    ЛКМ   Выстрел" if game.rig.scope>0 else "ПКМ   Прицел    ·    ЛКМ   Выстрел"
	var book:Book=game.book
	if game.rig.free:next="Отпусти C для наведения"
	elif not book.outgoing.is_empty():
		next="Удерживай ЛКМ для серии выстрелов"
		if book.reveal>=.04:
			next="Разбери попадание через паузу" if book.outgoing[0].hit.frame.live else "Остов не в счёт. Выбери другую цель."
	elif s.shots>0 and s.hits==0 and game.sim.shells.is_empty():
		# An airborne round or a hit on a wreck isn't a miss.
		next="Мимо. Дай орудию навестись."
	word(x,y+25.,next,16,BONE,strong,0,true,limit)

func _task()->void:
	var s:Dictionary=game.stats
	var cfg:Ops=game.cfg
	var x:=37.
	var y:=45.
	var title:String=Ops.MODES[cfg.mission].to_upper()
	wash(Rect2(0,13,486,103),Color(BLACK,.73),Color(BLACK,0.))
	word(x,y,title,19,BONE,head,0,true)
	word(width-39.,y+8.,Ops.clock_text(s.clock),18,BONE,numeric,2,true)
	word(width-39.,y+34.,"Esc   Пауза",16,BONE,strong,2,true)
	if cfg.mission==3:
		block(x-14.,y-17.,3.,69. if cfg.hints else 44.,GOLD)
		_range_progress(s,x,y+27.)
		return
	var p:Vector2=game.units[0].p
	var d:float=p.distance_to(s.objective)
	var text:String
	var color:=GOLD
	if cfg.mission==1:
		text="Волна %d из %d   /   Осталось %s"%[s.wave,s.waves,Ops.clock_text(s.remaining,true)]
		if s.progress>.01:
			text="Захват врагом   %d %%"%roundi(s.progress*100.)
			color=enemy
	elif d>s.radius:
		text=s.goal_name+"    /    %d м"%roundi(d)
	elif s.contested:
		text="Противник на рубеже"
		color=enemy
	else:
		text="Захват   %d %%"%roundi(s.progress*100.)
		color=LIME
	block(x-14.,y-17.,3.,44.,color)
	word(x,y+27.,text,17,color,strong,0,true,357.)
	if cfg.mission==2:
		for i in 3:
			var u:float=1. if i<s.step else (s.progress if i==s.step else 0.)
			block(x+i*87.,y+40.,82.,4.,Color(BONE,.26))
			block(x+i*87.,y+40.,82.*u,4.,LIME)
	elif s.progress>.0:
		block(x,y+40.,252.,4.,Color(BONE,.29))
		block(x,y+40.,252.*s.progress,4.,color)
	
func _dial(s:Dictionary)->void:
	var p:=Vector2(102.,height-104.)
	disk(p,74.,Color(BLACK,.63))
	ring(p,69.,Color(BONE,.32),1.3)
	for i in 32:
		var dir:=Vector2.UP.rotated(TAU*i/32.)
		stroke(p+dir*62.,p+dir*(56. if i%4==0 else 59.),Color(BONE,.61))
	var az:float=s.yaw-game.rig.pan
	var armor:=PackedVector2Array()
	for v in [Vector2(-15,-29),Vector2(-11,-36),Vector2(11,-36),Vector2(15,-29),Vector2(15,32),Vector2(-15,32),Vector2(-15,-29)]:
		armor.append(p+v.rotated(-az))
	poly(armor.slice(0,6),Color(BONE,.34))
	draw_polyline(armor,SOFT,1.45,true)
	for j in 2:
		var x:=float(j*2-1)*19.
		var ink:=_gear_color(s,"left" if j==0 else "right")
		stroke(p+Vector2(x,-32.).rotated(-az),p+Vector2(x,32.).rotated(-az),ink,6.5)
	disk(p,13.2,PINE)
	ring(p,13.2,_gear_color(s,"ring"),1.8)
	var barrel:=p+Vector2.UP.rotated(-az-s.turn)*54.
	stroke(p,barrel,INK,6.)
	stroke(p,barrel,_gear_color(s,"gun"),3.)
	var x:=p.x+94.
	var y:=p.y-30.
	word(x,y,Ops.VEHICLES[s.type],16,BONE,head,0,true)
	var value:="%d"%roundi(s.speed*3.6)
	word(x+53.,y+49.,value,43,BONE,display,2,true,67.)
	word(x+66.,y+49.,"км/ч",16,BONE,strong,0,true)
	station=s
	for j in 4:_crew_marker(Vector2(x+11.+j*30.,y+78.),j,10.2)
	cap(x+128.,y+82.,"X",BONE,25.,14)

func _tips(parts:Array,first_key:int)->void:
	# Measure the actual runs, including spaces at a colour boundary.
	var px:=16
	var span:=0.
	while true:
		span=0.
		for part in parts:span+=measure(part,px,strong)
		if span<=width-720. or px<=14:break
		px-=1
	var x:=mid.x-span*.5
	for i in parts.size():
		x+=word(x,height-17.,parts[i],px,GOLD if i%2==first_key else BONE,strong,0,true)

func _condition(s:Dictionary)->bool:
	# One priority slot. Keep the action fixed as the tenths tick down.
	var title:=""
	var seconds:=0.
	var key:=""
	var action:=""
	var tint:=GOLD
	var danger:=Color("ff976e") if not game.cfg.colourblind else enemy
	if s.blaze>0.:
		title="ПОЖАР"
		seconds=s.blaze
		tint=danger
		if s.bottles>0:
			key="F"
			action="Потушить"
		else:action="Нет огнетушителей"
	elif s.fixing:
		title="РЕМОНТ"
		seconds=s.repair_left
		if absf(s.speed)>=REPAIR_SPEED_LIMIT:
			title="ОСТАНОВКА"
			seconds=0.
		key="R"
		action="Отменить ремонт"
	elif not s.faults.is_empty():
		title=Ops.label(str(s.faults.keys()[0])).to_upper()
		tint=danger
		if absf(s.speed)>=REPAIR_SPEED_LIMIT:action="Остановись и нажми R"
		else:
			key="R"
			action="Начать ремонт"
	elif s.seats_wait>0.:
		title="СМЕНА МЕСТ"
		seconds=s.seats_wait
		key="X"
		action="Закрыть схему" if game.field_panel else "Экипаж и узлы"
	elif s.stun>0.:
		title="ОГЛУШЕНИЕ"
		seconds=s.stun
		action="Огонь недоступен"
	else:return false
	var x:=mid.x-245.
	var y:=height-149.
	block(x,y,490.,41.,Color(BLACK,.94))
	block(x,y,4.,41.,tint)
	word(x+17.,y+27.,title,18,tint,head,0,true,142. if seconds>0. else 210.)
	if seconds>0.:
		var time:=("%.1f с"%(ceilf(seconds*10.)*.1)).replace(".",",")
		word(x+230.,y+27.,time,17,BONE,numeric,2,true,69.)
	block(x+244.,y+7.,1.,27.,Color(BONE,.54))
	var dx:=x+259.
	if not key.is_empty():dx+=cap(dx,y+23.,key,GOLD,34.,16)+11.
	word(dx,y+27.,action,17,BONE,strong,0,true,x+478.-dx)
	return true

func _supplies(s:Dictionary)->void:
	var x:=mid.x-245.
	var y:=height-98.
	var practice:bool=game.cfg.mission==3
	for i in 2:
		var sx:=x+i*107.
		var active:bool=i==s.ammo
		block(sx,y,104.,52.,Color(BLACK,.92 if active else .74))
		if active:border(Rect2(sx,y,104.,52.),GOLD,1.8)
		word(sx+9.,y+20.,str(i+1),15,GOLD if active else BONE,numeric,0,true)
		var c:=BONE if active else Color("dadacf")
		word(sx+27.,y+21.,"ББ" if i==0 else "ОФ",16,c,head,0,true)
		word(sx+90.,y+40.,"∞" if practice else str(s.stock[i]),20,c,strong,2,true)
		var p:=Vector2(sx+31.,y+36.)
		block(p.x-10.,p.y-3.,19.,6.,c)
		block(p.x-12.,p.y-5.,2.,10.,c)
		poly(PackedVector2Array([p+Vector2(9,-3),p+Vector2(15,0),p+Vector2(9,3)]),c)
		if active and s.loading>.0:block(sx,y+49.,104.*(1.-clampf(s.loading/s.cycle,0.,1.)),3.,GOLD)
	for i in 2:
		var sx:=x+227.+i*133.
		block(sx,y,130.,52.,Color(BLACK,.77))
		var left:int=s.smoke if i==0 else s.bottles
		if left<=0:
			word(sx+65.,y+21.,"Дымовые шашки" if i==0 else "Огнетушители",15,BONE,f,1,true,122.)
			word(sx+65.,y+43.,"Нет",16,GOLD,strong,1,true)
			continue
		var label:="Дым" if i==0 else "Тушить"
		if i==1 and s.blaze>0.:border(Rect2(sx,y,130.,52.),GOLD,1.8)
		word(sx+11.,y+23.,"Q" if i==0 else "F",15,GOLD,numeric,0,true)
		word(sx+34.,y+23.,label,16,BONE,strong,0,true)
		var count:="× "+str(left)
		if i==0 and s.smoke_wait>0.:count="%.0f с"%ceilf(s.smoke_wait)
		word(sx+116.,y+44.,count,15,BONE,numeric,2,true)
	var alert:=_condition(s)
	if not game.cfg.hints:return
	if practice:_tips(RANGE_TIPS,1)
	elif alert:return
	elif game.rig.free:_tips(LOOK_TIPS,1)
	else:_tips(OPTIC_TIPS if game.rig.scope>0 else DRIVE_TIPS,0)

func _field_crew(s:Dictionary)->void:
	var y:=mid.y-236.
	var box:=Rect2(29.,y,390.,463.)
	draw_rect(box,Color(INK,.951))
	block(29.,y,390.,2.,FIRE)
	word(46.,y+34.,Ops.VEHICLES[s.type]+"   /   "+Ops.NAMES[s.type].to_upper(),19,GOLD,head)
	word(399.,y+33.,"X   Закрыть",15,SOFT,strong,2)
	rule(47.,y+48.,353.)
	draw_machine(Rect2(42.,y+68.,169.,256.),s,game.book.profile,false)
	for i in 9:
		var key:String=Ops.CELL_NAMES[4+i]
		var tint:=_gear_color(s,key)
		var baseline:=y+89.+26.*i
		var failure:=tint==FAULT
		block(223.,baseline-9.,7.,7.,tint)
		word(239.,baseline,Ops.PART_NAMES[4+i],15,tint if failure else SOFT,strong if failure else f,0,false,148.)
		if failure:word(396.,baseline,"!",16,FAULT,numeric,2)
	rule(47.,y+326.,353.)
	for i in 4:
		var x:=55.+i*89.
		var man:int=s.crew[i]
		word(x+27.,y+356.,Ops.CREW[i],13,SMOKE,strong,1,false,86.)
		_crew_marker(Vector2(x,y+382.),i,9.3)
		word(x+14.,y+387.,Ops.SURNAMES[man] if man>=0 else "Нет",14,_gear_color(s,"crew"+str(i)),strong,0,false,66.)
	word(48.,y+434.,"Z   Вид сверху" if game.book.profile else "Z   Вид сбоку",15,BONE,strong)
	word(399.,y+434.,"Esc → X   Подробнее",15,BONE,strong,2)
	
func _last_strike()->void:
	var journal:Book=game.book
	if journal.reveal<.04 or journal.outgoing.is_empty():return
	var rec:Dictionary=journal.outgoing[0]
	var d:Dictionary=rec.hit
	var y:=96.
	var x:=width-336.
	var guide:bool=game.cfg.mission==3 and game.cfg.hints
	block(x,y,302.,205. if guide else 174.,Color(INK,.95))
	rule(x,y,302.,enemy if d.through else GOLD)
	draw_machine(Rect2(x+7.,y+10.,123.,153.),d.frame,true,false,-1,d,4.45-journal.reveal)
	word(x+140.,y+31.,"ПО ЦЕЛИ   /   "+Ops.VEHICLES[rec.unit.type],15,BONE,head,0,false,153.)
	var loss:bool=rec.destroyed and d.frame.live
	var title:String="Выведен из боя" if loss else ("Пробитие" if d.through else str(d.result).get_slice(" · ",0))
	word(x+140.,y+60.,title,18,enemy if d.through or loss else GOLD,strong,0,false,153.)
	var info:=PackedStringArray()
	if d.fire:info.append("Пожар")
	for key in d.parts:info.append(Ops.label(key))
	if info.is_empty() and d.frame.live:info.append("Без повреждений")
	for j in mini(info.size(),4):word(x+140.,y+86.+j*23,info[j],15,BONE,f,0,false,153.)
	if guide:
		rule(x+12.,y+170.,278.,Color(BONE,.31))
		word(x+15.,y+193.,"W / S",16,GOLD,numeric)
		word(x+79.,y+193.,"Выбор узла в разборе",16,BONE,strong,0,false,211.)

func _driver_message(s:Dictionary)->void:
	if game.message_time<=0.:return
	# The persistent slot already explains these actions from the current
	# snapshot. A transient echo can be obsolete by the very next tick.
	var text:String=game.message
	if s.blaze>0. and (text.begins_with("Пожар!") or text in ["Нет огнетушителей","Экипаж приступил к ремонту","Остановись для ремонта"]):return
	if s.fixing and text in ["Экипаж приступил к ремонту","Остановись для ремонта"]:return
	var w:=minf(490.,measure(text,18,strong)+38.)
	var y:=height-186.
	block(mid.x-w*.5,y-24.,w,35.,Color(BLACK,.91))
	word(mid.x,y,text,18,game.message_tint,strong,1,true,w-26.)
	
func _instruments()->void:
	var s:Dictionary=game.units[0]
	var optic:bool=game.rig.scope>0
	if optic:_lens_cover()
	else:draw_texture_rect(vignette,page,false)
	wash(Rect2(0.,0.,width,136.),Color(.003,.011,.01,.5),Color(.011,.018,.016,0.),true)
	wash(Rect2(0.,height-193.,width,193.),Color(.011,.018,.016,.0),Color(.006,.013,.012,.66),true)
	_heading_ticks(game.rig.pan)
	_markers(optic)
	_sight(optic)
	_task()
	_dial(s)
	_supplies(s)
	miniature()
	if game.field_panel:_field_crew(s)
	_last_strike()
	_driver_message(s)
