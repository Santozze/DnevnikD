package ru.santozze.dnevnik

import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import kotlin.math.*

private fun SpiralFlow(arm:Int,t:Float,morph:Float,side:Float): Offset {
    val a = arm*PI.toFloat()/6 + (1-t)*(1.42f+2*(1-morph))
    val c = cos(a)
    val s = sin(a)
    val r = side*.44f*t/(1+morph*((c.pow(6)+s.pow(6)).pow(1f/6f)-1))
    return Offset(side/2+c*r,side/2+s*r)
}

private fun DrawScope.FlowParticles(side:Float,t:Float) {
    repeat(120) { i ->
        val f = (i/12+1)/10f
        val u = (t*1.8f-f*.33f).coerceIn(0f,1f)
        val dest = SpiralFlow(i%12,f,u,side)
        val a = i*2.4f+u*4
        val d = side*(1-u)*(.65f+f*.4f)
        drawCircle(Color.White,(.6f+f*1.6f)*density,dest+Offset(cos(a)*d,sin(a)*d),alpha=min(1f,t*8)*(1-u*u))
    }
}

@Composable
internal fun MorphingSymbol(modifier:Modifier, progress:()->Float = { 1f }) {
    Canvas(modifier) {
        val t = progress()
        val side = size.minDimension
        val morph = ((t-.18f)*1.5f).coerceIn(0f,1f)
        if(t<.8f) FlowParticles(side,t)
        repeat(12) { arm ->
            val path = Path().apply {
                moveTo(side/2,side/2)
                for(i in 1..48) {
                    val p = SpiralFlow(arm,i/48f*morph,morph,side)
                    lineTo(p.x,p.y)
                }
            }
            drawPath(path,Color.White,alpha=morph,style=Stroke(
                width=side*if(arm%3==0) .046f else .024f,cap=StrokeCap.Round,join=StrokeJoin.Round))
        }
    }
}

private fun DrawScope.RadialCore(c:Offset,r:Float) {
    drawCircle(Brush.radialGradient(listOf(Color.White,Color.White.copy(.18f),Color.Transparent),c,r),r,c)
    val star = Path()
    repeat(8) { i ->
        val a = i*PI.toFloat()/4
        val d = r*if(i%2==0) .7f else .08f
        if(i==0) star.moveTo(c.x+d,c.y) else star.lineTo(c.x+cos(a)*d,c.y+sin(a)*d)
    }
    star.close()
    drawPath(star,Color.White)
}

private fun DrawScope.RadialFlow(phase:Float) {
    val w = size.width
    val h = size.height
    val c = Offset(w*.79f,h*.42f)
    val tau = 2*PI.toFloat()
    repeat(54) { i ->
        val a = i/6*tau/9 + i%6*.036f + .08f*sin(phase)
        fun ray(angle:Float,r:Float) = c+Offset(cos(angle)*r,sin(angle)*r)
        val p = ray(a+.9f,h*.5f)
        val q = ray(a-.4f,w*.48f)
        val end = ray(a,w)
        val path = Path().apply {
            moveTo(c.x,c.y)
            cubicTo(p.x,p.y,q.x,q.y,end.x,end.y)
        }
        val major = i%6==0
        drawPath(path,Color.White,alpha=if(major) .55f else .22f,
            style=Stroke(width=if(major) density else density*.45f))
        if(major) {
            val t = (phase/tau+i/54f)%1f
            val u = 1-t
            drawCircle(Color.White,density,c*(u*u*u)+p*(3*u*u*t)+q*(3*u*t*t)+end*(t*t*t))
        }
    }
    RadialCore(c,min(42.dp.toPx(),h*.32f))
}

@Composable
internal fun BoxScope.FlowBackground(busy:Boolean=false) {
    val phase = remember { Animatable(0f) }
    LaunchedEffect(busy) {
        if(android.animation.ValueAnimator.areAnimatorsEnabled()) {
            phase.snapTo(0f)
            phase.animateTo(2*PI.toFloat(),infiniteRepeatable(tween(if(busy) 1800 else 12000,easing=LinearEasing)))
        }
    }
    Canvas(Modifier.matchParentSize()) {
        RadialFlow(phase.value)
        drawRect(Brush.horizontalGradient(listOf(Color.Black.copy(.86f),Color.Black.copy(.58f),Color.Transparent,Color.Transparent)))
    }
}

private fun flowCell(i:Int,count:Int,bend:Float,edge:Float) = GenericShape { size,_ ->
    val w = size.width
    val h = size.height
    val sign = if(i/2%2==0) 1f else -1f
    val a = w*(.5f-sign*.13f)
    val b = w*(.5f+sign*.13f)
    val x = if(i%2==0) 0f else w
    val top = if(i<2) 0f else -sign*edge
    val low = if((i/2+1)*2>=count) 0f else sign*edge
    moveTo(x,top)
    quadraticBezierTo((x+a)/2,-top*1.6f,a,0f)
    if(i==count-1 && i%2==0) {
        quadraticBezierTo((w+a)/2,-top*1.6f,w,top)
        lineTo(w,h)
    } else cubicTo(a+sign*w*bend,h*.31f,b-sign*w*bend,h*.69f,b,h)
    quadraticBezierTo((x+b)/2,h-low*1.6f,x,h+low)
    close()
}

@Composable
internal fun OrganicHomework(items:List<HomeworkItem>,compact:Boolean,detail:@Composable (HomeworkItem)->Unit) {
    val groups = remember(items) { items.groupBy { it.subject } }
    var selected by rememberSaveable { mutableStateOf<String?>(null) }
    var large by rememberSaveable { mutableStateOf(false) }
    var page by rememberSaveable { mutableIntStateOf(12) }
    val ids = groups.keys.take(if(compact) 4 else page)
    val bend by animateFloatAsState(if(selected==null) .24f else .09f,label="Organic Morph")
    val height by animateDpAsState(if(compact) 90.dp else if(large) 158.dp else 116.dp,label="Zoom")
    val edge = with(androidx.compose.ui.platform.LocalDensity.current) { 13.dp.toPx() }
    if(!compact) TextButton(onClick={ large=!large }) { Text(if(large) "− Обычный размер" else "＋ Крупнее") }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(23.dp)).background(Color(0xff111111)).animateContentSize()) {
        ids.chunked(2).forEachIndexed { row,pair ->
            Box(Modifier.fillMaxWidth().height(height)) {
                pair.forEachIndexed { col,subject ->
                    val i = row*2+col
                    val chosen = subject==selected
                    val shape = remember(i,ids.size,bend,edge) { flowCell(i,ids.size,bend,edge) }
                    val tone by animateColorAsState(if(chosen) Color(0xffeeeeee) else Color(0xff1a1a1a + (i*3%5)*0x080808L),label="Subject")
                    val ink = if(chosen) Color.Black else Color.White
                    Box(Modifier.matchParentSize().clip(shape).background(tone)
                        .clickable { selected = if(chosen) null else subject }
                        .semantics { this.selected=chosen }) {
                        Canvas(Modifier.matchParentSize()) {
                            val outline = shape.createOutline(size,layoutDirection,this)
                            drawOutline(outline,Color.White.copy(.5f),style=Stroke(density))
                        }
                        Column(Modifier.align(if(pair.size==1) Alignment.Center else if(col==0) Alignment.CenterStart else Alignment.CenterEnd)
                            .fillMaxWidth(if(pair.size==1) .85f else .48f).padding(horizontal=10.dp),
                            horizontalAlignment=Alignment.CenterHorizontally) {
                            Text(groups[subject].orEmpty().size.toString(),color=ink,fontFamily=FontFamily.Monospace,fontSize=if(large) 39.sp else 27.sp)
                            Text(subject.ifBlank { "Без предмета" },fontSize=if(large) 16.sp else 12.sp,
                                lineHeight=if(large) 19.sp else 15.sp,color=ink,maxLines=2,textAlign=TextAlign.Center,overflow=TextOverflow.Ellipsis)
                        }
                    }
                }
            }
            val key = selected
            if(key!=null && key in pair) androidx.compose.runtime.key(key) {
                var limit by remember { mutableIntStateOf(20) }
                val entries = groups[key].orEmpty()
                Column(Modifier.padding(horizontal=8.dp,vertical=17.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
                    entries.take(limit).forEach { detail(it) }
                    if(limit<entries.size) TextButton(onClick={limit+=20}) { Text("Ещё задания") }
                }
            }
        }
    }
    if(!compact && ids.size<groups.size) TextButton(onClick={page+=12}) { Text("Ещё предметы") }
}
