package ru.santozze.dnevnik

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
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

private fun profile(session:NetSchool.Session):String {
    val result=JSONObject(session.get("/webapi/student/diary/init"))
    val students=result.optJSONArray("students")
    val id=result.optString("currentStudentId").toLongOrNull()?.takeIf { it>0 }
        ?: students?.optJSONObject(0)?.optLong("studentId")?.takeIf { it>0 }
        ?: error("No student")
    for(i in 0 until (students?.length() ?: 0)) {
        val student=students?.optJSONObject(i) ?: continue
        if(student.optLong("studentId")==id) return student.optString("nickName").ifBlank { "Ученик" }
    }
    return "Ученик"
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
    LaunchedEffect(Unit) { verify() }
    Box(Modifier.fillMaxWidth().height(100.dp)) {
        FlowBackground(busy)
        Text("Сетевой город",modifier=Modifier.padding(16.dp),style=MaterialTheme.typography.titleLarge)
    }
    if(status.isNotEmpty()) Text(status)
    if(busy) LinearProgressIndicator(Modifier.fillMaxWidth())
    else if(connected) {
        Text("Профиль подтверждён. Дневник на устройстве ведётся отдельно.")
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
