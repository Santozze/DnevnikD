package ru.santozze.dnevnik

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.*
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.*
import javax.crypto.spec.GCMParameterSpec

// Void Diary 1.4 regional directory. Never restore an arbitrary origin from a backup.
val regions = linkedMapOf(
    "Алтайский край" to "https://netschool.edu22.info",
    "Амурская область" to "https://region.obramur.ru",
    "Волгоградская область" to "https://sgo.volganet.ru",
    "Забайкальский край" to "https://region.zabedu.ru",
    "Калужская область" to "https://edu.admoblkaluga.ru:444",
    "Камчатский край" to "https://school.sgo41.ru",
    "Костромская область" to "https://netschool.eduportal44.ru",
    "Краснодарский край" to "https://sgo.rso23.ru",
    "Ленинградская область" to "https://e-school.obr.lenreg.ru",
    "Московская область (Черноголовка)" to "https://journal.nschg.ru",
    "Приморский край" to "https://sgo.prim-edu.ru",
    "Республика Бурятия" to "https://deti.obr03.ru",
    "Республика Коми" to "https://giseo.rkomi.ru",
    "Республика Марий Эл" to "https://sgo.mari-el.gov.ru",
    "Республика Мордовия" to "https://sgo.e-mordovia.ru",
    "Республика Саха (Якутия)" to "https://sgo.e-yakutia.ru",
    "Самарская область" to "https://asurso.ru",
    "Сахалинская область" to "https://netcity.admsakhalin.ru:11111",
    "Тверская область" to "https://sgo.tvobr.ru",
    "Томская область" to "https://sgo.tomedu.ru",
    "Тульская область" to "https://sgo.edu71.ru",
    "Ульяновская область" to "https://sgo.cit73.ru",
    "Чувашская Республика" to "https://net-school.cap.ru",
    "Ямало-Ненецкий АО" to "https://sgo.yanao.ru",
)

private class SchoolVault(context:Context) {
    private val file = java.io.File(context.noBackupFilesDir,"esyd-school.bin")
    private val alias = "esyd.school.v1"
    private fun key():SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        return ks.getKey(alias,null) as? SecretKey ?: KeyGenerator.getInstance("AES","AndroidKeyStore").run {
            init(KeyGenParameterSpec.Builder(alias,KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes("GCM").setEncryptionPaddings("NoPadding").build())
            generateKey()
        }
    }
    fun clear() { android.util.AtomicFile(file).delete() }
    fun save(session:NetSchool.Session) {
        val json = JSONObject().put("url",session.base).put("at",session.at).put("cookies",JSONObject(session.cookies))
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE,key())
        val data = cipher.iv+cipher.doFinal(json.toString().toByteArray())
        val store = android.util.AtomicFile(file)
        val out = store.startWrite()
        try { out.write(data); store.finishWrite(out) }
        catch(e:Exception) { store.failWrite(out); throw e }
    }
    fun load():NetSchool.Session? {
        if(!file.exists()) return null
        val data = android.util.AtomicFile(file).readFully()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE,key(),GCMParameterSpec(128,data.copyOfRange(0,12)))
        val json = JSONObject(String(cipher.doFinal(data,12,data.size-12),Charsets.UTF_8))
        return NetSchool.Session(json.getString("url")).also { s ->
            s.at=json.getString("at")
            val jar=json.getJSONObject("cookies")
            jar.keys().forEach { s.cookies[it]=jar.getString(it) }
        }
    }
}

private fun student(session:NetSchool.Session):Pair<Long,String> {
    val result=JSONObject(session.get("/webapi/student/diary/init"))
    val students=result.optJSONArray("students")
    val id=result.optString("currentStudentId").toLongOrNull()?.takeIf { it>0 }
        ?: students?.optJSONObject(0)?.optLong("studentId")?.takeIf { it>0 }
        ?: error("No student")
    for(i in 0 until (students?.length() ?: 0)) {
        val student=students?.optJSONObject(i) ?: continue
        if(student.optLong("studentId")==id) return id to student.optString("nickName").ifBlank { "Ученик" }
    }
    return id to "Ученик"
}

private fun profile(session:NetSchool.Session) = student(session).second

private fun timetable(session:NetSchool.Session,offset:Int):List<String> {
    val (id,_) = student(session)
    val monday = java.time.LocalDate.now().with(java.time.DayOfWeek.MONDAY).plusWeeks(offset.toLong())
    val year = runCatching { JSONObject(session.get("/webapi/years/current")).getLong("id") }.getOrNull()
    val path = "/webapi/student/diary?studentId=$id&weekStart=$monday&weekEnd="+monday.plusDays(6)+
        (year?.let { "&yearId=$it" } ?: "")+"&withLaAssigns=true&withPastMandatory=true"
    return schoolWeek(JSONObject(session.get(path)))
}

internal fun schoolWeek(data:JSONObject):List<String> = buildList {
    val days=data.getJSONArray("weekDays")
    for(i in 0 until days.length()) {
        val day=days.getJSONObject(i)
        val lessons=day.optJSONArray("lessons") ?: continue
        for(j in 0 until lessons.length()) {
            val lesson=lessons.getJSONObject(j)
            val title=lesson.optString("subjectName")
            if(title.isBlank()) continue
            val lines=mutableListOf(day.optString("date").take(10)+"  ·  "+lesson.optString("startTime").take(5),
                title+"  "+lesson.optString("room",""))
            val tasks=lesson.optJSONArray("assignments")
            for(n in 0 until (tasks?.length() ?: 0)) {
                val task=tasks?.optJSONObject(n) ?: continue
                val mark=task.optJSONObject("mark")?.optString("mark")
                if(!mark.isNullOrBlank() && mark!="null") lines.add("Оценка  "+mark)
                if(task.optInt("typeId")==3) lines.add("ДЗ  "+task.optString("assignmentName"))
            }
            add(lines.joinToString("\n"))
        }
    }
}

@Composable
internal fun SchoolLink() {
    val context=androidx.compose.ui.platform.LocalContext.current
    val prefs=remember { context.getSharedPreferences("appearance",Context.MODE_PRIVATE) }
    val vault=remember { SchoolVault(context) }
    val scope=rememberCoroutineScope()
    var region by remember { mutableStateOf(regions.keys.first()) }
    var expanded by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var schools by remember { mutableStateOf(emptyList<NetSchool.School>()) }
    var school by remember { mutableStateOf<NetSchool.School?>(null) }
    var user by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var status by remember { mutableStateOf("") }
    var connected by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(true) }
    var portalLogin by remember { mutableStateOf<PortalLogin?>(null) }
    var portalStatus by remember { mutableStateOf("") }
    var portalSession by remember { mutableStateOf<PortalSession?>(null) }
    val portalVault = remember { PortalVault(context) }
    fun request(action:suspend ()->Unit) {
        busy=true
        status=""
        scope.launch {
            try { action() }
            catch(e:CancellationException) { throw e }
            catch(e:Exception) {
                status=when(e) {
                    is java.net.UnknownHostException, is java.net.SocketTimeoutException -> "Проверьте подключение и доступность школы."
                    else -> "Не удалось подтвердить профиль. Проверьте школу и данные входа. Возможно, требуется вход через Госуслуги."
                }
            } finally { busy=false }
        }
    }
    fun verify() = request {
        val result=withContext(Dispatchers.IO) { vault.load()?.let { it.base to profile(it) } }
        if(result!=null) {
            connected=true
            status=result.second+" · "+result.first
        }
    }
    LaunchedEffect(Unit) { verify(); portalSession = withContext(Dispatchers.IO) { runCatching { portalVault.load() }.getOrNull() } }
    Box(Modifier.fillMaxWidth().height(100.dp)) {
        FlowBackground(busy)
        Text("Сетевой город",modifier=Modifier.padding(16.dp),style=MaterialTheme.typography.titleLarge)
    }
    if(status.isNotEmpty()) Text(status)
    Text("Подключение школьного аккаунта", style=MaterialTheme.typography.titleMedium)
    Text("Выберите способ входа. Для авторизации откроется официальный портал.", style=MaterialTheme.typography.bodySmall)
    SchoolProvider.values().forEach { provider ->
        OutlinedButton(modifier=Modifier.fillMaxWidth(),enabled=portalLogin==null && !busy,onClick={
            request { val login=withContext(Dispatchers.IO) { SchoolPortalAuth.begin(provider) }; portalLogin=login }
        }) { Text("Войти · "+provider.title) }
    }
    portalSession?.let { session ->
        Text("Подключено: "+session.provider.title)
        Text("Сессия сохранена в защищённом хранилище Android.", style=MaterialTheme.typography.bodySmall)
        TextButton(onClick={ portalVault.clear(); portalSession=null; portalStatus="Школьный аккаунт отключён." }) { Text("Отключить школьный аккаунт") }
    }
    if(portalStatus.isNotBlank()) Text(portalStatus, color=MaterialTheme.colorScheme.error)
    portalLogin?.let { login ->
        SchoolPortalWebLogin(login=login,onCancel={portalLogin=null},onComplete={session ->
            scope.launch { try { withContext(Dispatchers.IO) { portalVault.save(session) }; portalSession=session; portalStatus="" }
                catch(e:Exception) { portalStatus="Не удалось безопасно сохранить сессию: "+(e.localizedMessage ?: "ошибка") }; portalLogin=null }
        },onError={portalStatus=it})
    }
    if(busy) LinearProgressIndicator(Modifier.fillMaxWidth())
    else if(connected) {
        Text("Данные школы доступны для просмотра. Личные записи хранятся отдельно.")
        var offset by remember { mutableIntStateOf(0) }
        var rows by remember { mutableStateOf(emptyList<String>()) }
        var note by remember { mutableStateOf("") }
        Row(horizontalArrangement=Arrangement.spacedBy(4.dp)) {
            listOf("Прошлая","Текущая","Следующая").forEachIndexed { index,title ->
                FilterChip(selected=offset==index-1,onClick={offset=index-1},label={Text(title,style=MaterialTheme.typography.labelSmall)})
            }
        }
        LaunchedEffect(offset) {
            rows=emptyList()
            note="Загружаем неделю…"
            try {
                rows=withContext(Dispatchers.IO) { timetable(requireNotNull(vault.load()),offset) }
                note=if(rows.isEmpty()) "Нет уроков за эту неделю" else ""
            } catch(e:CancellationException) { throw e }
            catch(e:Exception) { note="Не удалось получить неделю. Обновите профиль." }
        }
        if(note.isNotEmpty()) Text(note)
        rows.forEach { line -> Card(Modifier.fillMaxWidth()) { Text(line,Modifier.padding(14.dp)) } }
        TextButton(onClick={ connected=false; verify() }) { Text("Обновить профиль") }
    } else {
        Box {
            TextButton(onClick={expanded=true}) { Text("$region  ▾") }
            DropdownMenu(expanded=expanded,onDismissRequest={expanded=false}) {
                regions.keys.forEach { name ->
                    DropdownMenuItem(text={Text(name)},onClick={
                        region=name; expanded=false; schools=emptyList(); school=null; password=""; status=""
                    })
                }
            }
        }
        Text(regions.getValue(region),style=MaterialTheme.typography.bodySmall)
        OutlinedTextField(query,{query=it; school=null; schools=emptyList(); password=""},Modifier.fillMaxWidth(),singleLine=true,label={Text("Название школы")})
        TextButton(enabled=query.isNotBlank(),onClick={ request {
            schools=withContext(Dispatchers.IO) { NetSchool.schools(regions.getValue(region),query) }
            if(schools.isEmpty()) status="Школы не найдены"
        } }) { Text("Найти школу") }
        if(school==null) schools.take(30).forEach { entry ->
            TextButton(onClick={school=entry}) { Text(entry.name) }
        } else {
            TextButton(onClick={school=null;password=""}) { Text(school!!.name+"  ▾") }
            OutlinedTextField(user,{user=it},Modifier.fillMaxWidth(),singleLine=true,label={Text("Школьный логин")})
            OutlinedTextField(password,{password=it},Modifier.fillMaxWidth(),singleLine=true,
                visualTransformation=PasswordVisualTransformation(),label={Text("Пароль школы")})
            Button(enabled=user.isNotBlank() && password.isNotEmpty(),onClick={
                val secret=password
                val id=school!!.id
                password=""
                request {
                    val result=withContext(Dispatchers.IO) {
                        val session=NetSchool.login(regions.getValue(region),id,user.trim(),secret)
                        session to profile(session)
                    }
                    currentCoroutineContext().ensureActive()
                    vault.save(result.first)
                    status=result.second+" · "+result.first.base
                    connected=true
                }
            }) { Text("Привязать профиль") }
        }
    }
    if(!busy && java.io.File(context.noBackupFilesDir,"esyd-school.bin").exists()) {
        TextButton(onClick={ vault.clear(); connected=false; status=""; user=""; password="" }) { Text("Отвязать на устройстве") }
    }
    Text("Личные пометки · только на этом устройстве")
    listOf("class" to "Класс","subgroup" to "Подгруппа").forEach { (key,title) ->
        var value by remember { mutableStateOf(prefs.getString(key,"").orEmpty()) }
        OutlinedTextField(value,{ value=it.take(40); prefs.edit().putString(key,value).apply() },
            Modifier.fillMaxWidth(),singleLine=true,label={Text(title)})
    }
}

internal suspend fun needsSchoolAttention(context:Context):Boolean = withContext(Dispatchers.IO) {
    try {
        SchoolVault(context).load()?.let { profile(it) }
        false
    } catch (e:CancellationException) { throw e }
    catch (e:Exception) { true }
}


@Composable
private fun SchoolPortalWebLogin(login:PortalLogin,onCancel:()->Unit,onComplete:(PortalSession)->Unit,onError:(String)->Unit) {
    var completed by remember(login) { mutableStateOf(false) }
    var message by remember(login) { mutableStateOf("Откройте официальный сайт и завершите вход.") }
    androidx.compose.ui.window.Dialog(onDismissRequest=onCancel,properties=androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth=false)) {
        Column(Modifier.fillMaxWidth().fillMaxHeight(.92f).padding(12.dp).clip(RoundedCornerShape(24.dp)).background(MaterialTheme.colorScheme.surface)) {
            Row(Modifier.fillMaxWidth().padding(12.dp),verticalAlignment=Alignment.CenterVertically) {
                Text(login.provider.title,modifier=Modifier.weight(1f),style=MaterialTheme.typography.titleMedium)
                TextButton(onClick=onCancel){Text("Закрыть")}
            }
            Text(message,Modifier.padding(horizontal=14.dp),style=MaterialTheme.typography.bodySmall)
            androidx.compose.ui.viewinterop.AndroidView(modifier=Modifier.fillMaxSize().weight(1f),factory={ ctx ->
                android.webkit.WebView(ctx).apply {
                    settings.javaScriptEnabled=true
                    settings.domStorageEnabled=true
                    // ESIA / Госуслуги rely on cross-site cookies and may open an auth
                    // step in a new window. Keep navigation inside this verified WebView.
                    settings.javaScriptCanOpenWindowsAutomatically=true
                    settings.setSupportMultipleWindows(true)
                    settings.allowFileAccess=false
                    settings.allowContentAccess=false
                    settings.mixedContentMode=android.webkit.WebSettings.MIXED_CONTENT_NEVER_ALLOW
                    val cookieManager=android.webkit.CookieManager.getInstance()
                    cookieManager.setAcceptCookie(true)
                    cookieManager.setAcceptThirdPartyCookies(this,true)
                    webChromeClient=object:android.webkit.WebChromeClient(){
                        override fun onCreateWindow(view:android.webkit.WebView?,isDialog:Boolean,isUserGesture:Boolean,resultMsg:android.os.Message?):Boolean {
                            val transport=resultMsg?.obj as? android.webkit.WebView.WebViewTransport ?: return false
                            val popup=android.webkit.WebView(ctx)
                            popup.settings.javaScriptEnabled=true
                            popup.settings.domStorageEnabled=true
                            popup.webViewClient=object:android.webkit.WebViewClient(){
                                override fun shouldOverrideUrlLoading(popupView:android.webkit.WebView?,request:android.webkit.WebResourceRequest?):Boolean {
                                    val target=request?.url?.toString() ?: return true
                                    this@apply.loadUrl(target)
                                    popupView?.destroy()
                                    return true
                                }
                            }
                            transport.webView=popup
                            resultMsg.sendToTarget()
                            return true
                        }
                    }
                    webViewClient=object:android.webkit.WebViewClient(){
                        override fun shouldOverrideUrlLoading(view:android.webkit.WebView?,request:android.webkit.WebResourceRequest?):Boolean {
                            val url=request?.url?.toString() ?: return true
                            if(login.provider!=SchoolProvider.MOSCOW && url.startsWith(login.provider.callback)){
                                if(!completed){completed=true;try{onComplete(SchoolPortalAuth.finish(login,url))}
                                    catch(e:Exception){completed=false;message=e.localizedMessage ?: "Не удалось завершить вход";onError(message)}}
                                return true
                            }
                            val uri=android.net.Uri.parse(url)
                            if(uri.scheme!="https") return true
                            val host=uri.host ?: return true
                            val allowed=when(login.provider){
                                SchoolProvider.GOSUSLUGI -> host=="esia.gosuslugi.ru" || host.endsWith(".gosuslugi.ru") || host=="www.gosuslugi.ru"
                                SchoolProvider.MOSREG -> host=="authedu.mosreg.ru" || host.endsWith(".mosreg.ru") || host.endsWith(".gosuslugi.ru")
                                SchoolProvider.MOSCOW -> host=="school.mos.ru" || host.endsWith(".mos.ru") || host.endsWith(".mosreg.ru")
                            }
                            if(!allowed){message="Переход на сторонний сайт заблокирован.";onError(message);return true}
                            val token=uri.getQueryParameter("token")
                            if(login.provider!=SchoolProvider.GOSUSLUGI && !token.isNullOrBlank() && !completed){
                                completed=true;onComplete(PortalSession(login.provider,token));return true
                            }
                            return false
                        }
                        override fun onReceivedError(view:android.webkit.WebView?,request:android.webkit.WebResourceRequest?,error:android.webkit.WebResourceError?){
                            super.onReceivedError(view,request,error)
                            if(request?.isForMainFrame==true && !completed){
                                message="Не удалось загрузить страницу входа. Проверьте интернет и повторите попытку."
                                onError(message)
                            }
                        }
                        override fun onReceivedHttpError(view:android.webkit.WebView?,request:android.webkit.WebResourceRequest?,response:android.webkit.WebResourceResponse?){
                            super.onReceivedHttpError(view,request,response)
                            if(request?.isForMainFrame==true && !completed && response!=null && response.statusCode>=400){
                                message="Портал вернул ошибку HTTP ${response.statusCode}. Попробуйте позже."
                                onError(message)
                            }
                        }
                        override fun onPageFinished(view:android.webkit.WebView?,url:String?){
                            super.onPageFinished(view,url)
                            if(completed || login.provider==SchoolProvider.GOSUSLUGI || view==null)return
                            val cookie=android.webkit.CookieManager.getInstance().getCookie(url ?: "") ?: return
                            val session=SchoolPortalAuth.fromWebCookies(login.provider,cookie)
                            if(session!=null){completed=true;onComplete(session)}
                        }
                    }
                    loadUrl(login.url)
                }
            })
        }
    }
}
