package ru.santozze.dnevnik;

// Adapted from Dnevnik 3.2, assets/dev/source.zip, NetSchool.java.
// Only the school directory and first-party password grant are used.
import org.json.*;
import java.util.*;
import java.io.*;
import java.net.*;
import java.nio.charset.*;
import java.security.MessageDigest;

final class NetSchool {
    static final class Session {
        final String base;
        final Map<String, String> cookies = new LinkedHashMap<>();
        String at = "";


        Session(String base) {
            if (!SchoolLinkKt.getRegions().containsValue(base)) throw new IllegalArgumentException();
            this.base = base.endsWith("/") ? base.substring(0, base.length() - 1) : base;
        }

        String call(String method, String path, String form, boolean json, int timeout) throws Exception {
            HttpURLConnection c = (HttpURLConnection) new URL(base + path).openConnection();
            c.setConnectTimeout(timeout);
            c.setReadTimeout(timeout);
            c.setRequestMethod(method);
            c.setInstanceFollowRedirects(false);

            c.setRequestProperty("Accept", "application/json, text/plain, */*");
            c.setRequestProperty("Referer", base + "/");
            c.setRequestProperty("X-Requested-With", "XMLHttpRequest");
            if (!at.isEmpty()) {
                c.setRequestProperty("at", at);
            }
            if (!cookies.isEmpty()) {
                StringBuilder sb = new StringBuilder();
                for (Map.Entry<String, String> e : cookies.entrySet()) {
                    if (sb.length() > 0) {
                        sb.append("; ");
                    }
                    sb.append(e.getKey()).append('=').append(e.getValue());
                }
                c.setRequestProperty("Cookie", sb.toString());
            }
            if (form != null) {
                c.setDoOutput(true);
                c.setRequestProperty("Content-Type", json ? "application/json" : "application/x-www-form-urlencoded; charset=UTF-8");
                byte[] b = form.getBytes(StandardCharsets.UTF_8);
                try (OutputStream o = c.getOutputStream()) {
                    o.write(b);
                }
            }
            int code = c.getResponseCode();
            List<String> sc = c.getHeaderFields().get("Set-Cookie");
            if (sc != null) {
                for (String s : sc) {
                    String kv = s.split(";", 2)[0];
                    int i = kv.indexOf('=');
                    if (i > 0) {
                        cookies.put(kv.substring(0, i).trim(), kv.substring(i + 1).trim());
                    }
                }
            }
            InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
            String body = "";
            if (in != null) {
                ByteArrayOutputStream bo = new ByteArrayOutputStream();
                byte[] buf = new byte[8192];
                int n;
                while ((n = in.read(buf)) > 0) {
                    bo.write(buf, 0, n);
                    if (bo.size() > 8_000_000) {
                        break;
                    }
                }
                in.close();
                body = new String(bo.toByteArray(), StandardCharsets.UTF_8);
            }
            c.disconnect();

            if (code < 200 || code >= 300) throw new java.io.IOException("HTTP " + code);
            return body;
        }
        String get(String path) throws Exception { return call("GET",path,null,false,12000); }
        String post(String path,String form) throws Exception { return call("POST",path,form,false,12000); }
    }

    static String enc(String s) {
        try {
            return URLEncoder.encode(s, "UTF-8");
        } catch (Exception e) {
            return s;
        }
    }

    static String md5(byte[] b) throws Exception {
        byte[] d = MessageDigest.getInstance("MD5").digest(b);
        StringBuilder sb = new StringBuilder();
        for (byte x : d) {
            sb.append(String.format("%02x", x & 0xff));
        }
        return sb.toString();
    }

    public static final class School {
        public final String id;
        public final String name;

        School(String id, String name) {
            this.id = id;
            this.name = name;
        }
    }

    static String firstName(JSONObject o) {
        for (String k : new String[]{"name", "shortName", "fullName", "title"}) {
            String v = o.optString(k, "");
            if (!v.isEmpty() && !"null".equals(v)) {
                return v;
            }
        }
        return "";
    }

    static void collectSchools(Object j, List<School> out) {
        if (j instanceof JSONArray) {
            JSONArray a = (JSONArray) j;
            for (int i = 0; i < a.length(); i++) {
                collectSchools(a.opt(i), out);
            }
        } else if (j instanceof JSONObject) {
            JSONObject o = (JSONObject) j;
            String id = o.optString("id", "");
            String n = firstName(o);
            if (!id.isEmpty() && !n.isEmpty()) {
                out.add(new School(id, n));
            }
            for (String k : new String[]{"schools", "items", "data"}) {
                if (o.opt(k) != null) {
                    collectSchools(o.opt(k), out);
                }
            }
        }
    }

    /** Школы сервера по подстроке названия. Пробует новый и старый вариант API. */
    public static List<School> schools(String base, String query) throws Exception {
        Session s = new Session(base);
        List<School> out = new ArrayList<>();
        String q = query == null ? "" : query.trim().toLowerCase(java.util.Locale.ROOT);
        String[] paths = {
                "/webapi/schools/search?name=" + enc(query == null ? "" : query.trim()),
                "/webapi/addresses/schools?funcType=2",
                "/webapi/addresses/schools"
        };
        Exception last = null;
        for (String p : paths) {
            try {
                String r = s.get(p).trim();
                if (r.isEmpty()) {
                    continue;
                }
                Object j = r.startsWith("[") ? new JSONArray(r) : new JSONObject(r);
                List<School> all = new ArrayList<>();
                collectSchools(j, all);
                for (School x : all) {
                    if (q.isEmpty() || x.name.toLowerCase(java.util.Locale.ROOT).contains(q)) {
                        out.add(x);
                    }
                }
                if (!out.isEmpty()) {
                    return out;
                }
            } catch (Exception e) {
                last = e;
            }
        }
        if (out.isEmpty() && last != null) {
            throw last;
        }
        return out;
    }

    // ---------------------------------------------------------------- вход

    static Session login(String base, String scid, String user, String pass) throws Exception {
        Session s = new Session(base);
        try {
            s.get("/webapi/logindata");
        } catch (Exception ignored) {
        }
        JSONObject gd = new JSONObject(s.post("/webapi/auth/getdata", ""));
        String salt = gd.optString("salt", "");
        String lt = gd.optString("lt", "");
        String ver = gd.optString("ver", "");
        if (salt.isEmpty()) throw new IOException("Invalid challenge");
        byte[] pw = pass.getBytes(Charset.forName("windows-1251"));
        String pw2 = md5((salt + md5(pw)).getBytes(StandardCharsets.UTF_8));
        String form = "LoginType=1&scid=" + enc(scid) + "&UN=" + enc(user)
                + "&PW=" + enc(pw2.substring(0, Math.min(pass.length(), pw2.length())))
                + "&lt=" + enc(lt) + "&pw2=" + enc(pw2) + "&ver=" + enc(ver);
        String r = s.post("/webapi/login", form);
        JSONObject j = new JSONObject(r);
        String at = j.optString("at", "");
        if (at.isEmpty() || at.equals("null")) {
            String m = j.optString("message", "");
            throw new Exception(m.isEmpty() ? "сервер не выдал токен — неверный логин, пароль или школа" : m);
        }
        s.at = at;
        return s;
    }

}
