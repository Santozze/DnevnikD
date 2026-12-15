package ru.santozze.dnevnik

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import android.webkit.CookieManager
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

enum class SchoolProvider(val title:String, val startUrl:String, val callback:String) {
    GOSUSLUGI("Госуслуги · Моя школа","", "esyd-gosuslugi://auth"),
    MOSREG("Московская область","", "esyd-mosreg://auth"),
    MOSCOW("Москва · МЭШ","https://school.mos.ru/","")
}

data class PortalSession(
    val provider:SchoolProvider,
    val access:String,
    val refresh:String="",
    val profileId:String="",
    val cookies:String="",
    val userId:String="",
    val deviceId:String="",
    val instanceId:String="",
    val clientSecret:String="",
    val timestamp:String="",
    val state:String=""
)

data class PortalLogin(val provider:SchoolProvider,val url:String,val state:String="",val verifier:String="",val deviceId:String="",val instanceId:String="",val secret:String="",val timestamp:String="")

object SchoolPortalAuth {
    private const val ESIA="https://esia.gosuslugi.ru"
    private const val SCOPE="http://esia.gosuslugi.ru/usr_inf?mode=w http://esia.gosuslugi.ru/usr_sec?mode=w"
    private const val CALLBACK="https://www.gosuslugi.ru/tut-nichego-net"
    private const val UA="mp_gosuslugi_android_school/5.3.0.486"

    private fun enc(v:String)=URLEncoder.encode(v,"UTF-8")
    private fun form(v:Map<String,String>)=v.entries.joinToString("&"){enc(it.key)+"="+enc(it.value)}
    private fun request(url:String,method:String="GET",fields:Map<String,String> = emptyMap(),json:Boolean=false):Pair<Int,String>{
        val c=URL(url).openConnection() as HttpURLConnection
        c.connectTimeout=20000;c.readTimeout=30000;c.requestMethod=method;c.instanceFollowRedirects=false
        c.setRequestProperty("Accept","application/json")
        c.setRequestProperty("User-Agent",UA)
        if(fields.isNotEmpty()){
            c.doOutput=true
            c.setRequestProperty("Content-Type",if(json)"application/json" else "application/x-www-form-urlencoded")
            val body=if(json)JSONObject(fields).toString() else form(fields)
            c.outputStream.use{it.write(body.toByteArray(Charsets.UTF_8))}
        }
        val code=c.responseCode
        val stream=if(code>=400)c.errorStream else c.inputStream
        val body=stream?.bufferedReader()?.use{it.readText()} ?: ""
        c.disconnect()
        if(code !in 200..299) throw IllegalStateException("Сервис входа ответил HTTP $code")
        return code to body
    }
    private fun obj(s:String)=JSONObject(s)
    private fun b64(data:ByteArray)=Base64.getUrlEncoder().withoutPadding().encodeToString(data)
    private fun random(n:Int)=ByteArray(n).also{SecureRandom().nextBytes(it)}

    fun begin(provider:SchoolProvider):PortalLogin {
        return when(provider){
            SchoolProvider.MOSCOW -> PortalLogin(provider,provider.startUrl)
            SchoolProvider.MOSREG -> {
                val state=b64(random(24))
                val url="https://authedu.mosreg.ru/v3/auth/esia/login?"+form(mapOf("redirect_url" to provider.callback,"state" to state))
                PortalLogin(provider,url,state=state)
            }
            SchoolProvider.GOSUSLUGI -> {
                val device=java.util.UUID.randomUUID().toString()
                val instance=Base64.getEncoder().encodeToString(JSONObject().put("persistent",JSONObject().put("device_id",device))
                    .put("rnd_id",java.util.UUID.randomUUID().toString()).put("app_name","MP_SCHOOL")
                    .put("phone_model",android.os.Build.MODEL).put("os_type","android").put("os_version",android.os.Build.VERSION.RELEASE).toString().toByteArray())
                runCatching{request("$ESIA/esia-rs/api/public/v1/trm/ping?deviceId="+enc(instance))}
                val sign=obj(request("https://www.gosuslugi.ru/auth-provider/mobile/sign","POST",mapOf("scope" to SCOPE,"client_id" to "PGU"),true).second)
                val state=sign.optString("stateMarker");val secret=sign.optString("secret");val timestamp=sign.optString("time")
                check(state.isNotBlank()&&secret.isNotBlank()&&timestamp.isNotBlank()){ "Госуслуги не выдали параметры входа." }
                val verifier=b64(random(32))
                val challenge=b64(MessageDigest.getInstance("SHA-256").digest(verifier.toByteArray()))
                val query=mapOf("client_id" to "PGU","client_secret" to secret,"redirect_uri" to provider.callback,
                    "scope" to SCOPE,"response_type" to "fat_code","state" to state,"timestamp" to timestamp,
                    "code_challenge" to challenge,"code_challenge_method" to "S256","instanceId" to instance)
                PortalLogin(provider,"$ESIA/aas/oauth2/fc?"+form(query),state,verifier,device,instance,secret,timestamp)
            }
        }
    }

    fun finish(login:PortalLogin,callback:String):PortalSession {
        val uri=android.net.Uri.parse(callback)
        check(uri.scheme==android.net.Uri.parse(login.provider.callback).scheme && uri.host==android.net.Uri.parse(login.provider.callback).host){"Неверный адрес возврата после входа."}
        check(uri.getQueryParameter("error")==null){"Сервис отклонил вход."}
        val state=uri.getQueryParameter("state")
        check(state.isNullOrEmpty()||state==login.state){"Проверка безопасности не пройдена. Повторите вход."}
        val code=uri.getQueryParameter("fat_code") ?: uri.getQueryParameter("code")
        check(!code.isNullOrBlank()){"Сервис не вернул код авторизации."}
        if(login.provider==SchoolProvider.GOSUSLUGI){
            val token=obj(request("$ESIA/aas/oauth2/te","POST",mapOf("client_id" to "PGU","client_secret" to login.secret,"scope" to SCOPE,
                "state" to login.state,"timestamp" to login.timestamp,"instanceId" to login.instanceId,"redirect_uri" to CALLBACK,
                "token_type" to "Bearer","fat_code" to code,"grant_type" to "fat_code","terminal_name" to android.os.Build.MODEL,
                "terminal_type" to "Android","code_verifier" to login.verifier)).second)
            val access=token.optString("access_token");val user=token.optString("oid")
            check(access.isNotBlank()&&user.isNotBlank()){"Госуслуги не вернули данные сессии."}
            val saved=obj(request("https://www.gosuslugi.ru/auth-provider/mobile/saveToken","POST",mapOf(
                "id" to login.deviceId,"userId" to user,"name" to android.os.Build.MODEL,
                "expires" to token.optString("expires_in","3600"),"accessToken" to access,"type" to "Android",
                "refreshToken" to token.optString("refresh_token"),"entToken" to login.instanceId
            ),true).second)
            check(saved.optString("sessionId").isNotBlank()){"Госуслуги не создали сессию."}
            return PortalSession(login.provider,access,token.optString("refresh_token"),userId=user,deviceId=login.deviceId,
                instanceId=login.instanceId,clientSecret=login.secret,timestamp=login.timestamp,state=login.state,
                cookies="sp_session=${saved.optString("sessionId")}; acc_t=${saved.optString("accessToken",access)}")
        }
        val token=obj(request("https://authedu.mosreg.ru/v3/auth/token?"+form(mapOf("code" to code,"state" to login.state))).second)
        val access=listOf("mesh_access_token","token","access_token","auth_token").firstNotNullOfOrNull{token.optString(it).takeIf(String::isNotBlank)}
            ?: error("Портал не вернул токен доступа.")
        return PortalSession(login.provider,access,token.optString("mesh_refresh_token"),token.optString("profile_id"))
    }

    fun fromWebCookies(provider:SchoolProvider,cookies:String):PortalSession? {
        val allowed=if(provider==SchoolProvider.MOSCOW) listOf("school.mos.ru","dnevnik.mos.ru","mos.ru") else listOf("authedu.mosreg.ru","myschool.mosreg.ru","mosreg.ru")
        val tokenNames=listOf("aupd_token","auth_token","mes_session","mesh_access_token")
        val values=cookies.split(";").map{it.trim().split("=",limit=2)}.filter{it.size==2}.associate{it[0] to it[1]}
        val token=tokenNames.firstNotNullOfOrNull{values[it]?.takeIf(String::isNotBlank)} ?: return null
        return PortalSession(provider,token,values["refresh_token"] ?: values["mesh_refresh_token"] ?: "",values["profile_id"] ?: "",cookies)
    }
}

internal class PortalVault(context:Context){
    private val file=File(context.noBackupFilesDir,"esyd-portal-session.bin")
    private val alias="esyd.portal.v1"
    private fun key():SecretKey{
        val ks=java.security.KeyStore.getInstance("AndroidKeyStore").apply{load(null)}
        return ks.getKey(alias,null) as? SecretKey ?: KeyGenerator.getInstance("AES","AndroidKeyStore").run{
            init(KeyGenParameterSpec.Builder(alias,KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT).setBlockModes("GCM").setEncryptionPaddings("NoPadding").build());generateKey()
        }
    }
    fun save(s:PortalSession){
        val j=JSONObject().put("provider",s.provider.name).put("access",s.access).put("refresh",s.refresh).put("profile",s.profileId)
            .put("cookies",s.cookies).put("user",s.userId).put("device",s.deviceId).put("instance",s.instanceId)
            .put("secret",s.clientSecret).put("timestamp",s.timestamp).put("state",s.state)
        val c=Cipher.getInstance("AES/GCM/NoPadding");c.init(Cipher.ENCRYPT_MODE,key())
        val bytes=c.iv+c.doFinal(j.toString().toByteArray())
        val atomic=AtomicFile(file);val out=atomic.startWrite()
        try{out.write(bytes);atomic.finishWrite(out)}catch(e:Exception){atomic.failWrite(out);throw e}
    }
    fun load():PortalSession?{
        if(!file.exists())return null
        val b=AtomicFile(file).readFully();val c=Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE,key(),GCMParameterSpec(128,b.copyOfRange(0,12)))
        val j=JSONObject(String(c.doFinal(b,12,b.size-12),Charsets.UTF_8))
        return PortalSession(SchoolProvider.valueOf(j.getString("provider")),j.getString("access"),j.optString("refresh"),
            j.optString("profile"),j.optString("cookies"),j.optString("user"),j.optString("device"),j.optString("instance"),
            j.optString("secret"),j.optString("timestamp"),j.optString("state"))
    }
    fun clear(){AtomicFile(file).delete()}
}
