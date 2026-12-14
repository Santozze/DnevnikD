import Foundation
import CommonCrypto

typealias JSON = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func text(_ keys: String...) -> String {
        for key in keys {
            if let value = self[key] as? String, !value.clean.isEmpty { return value.clean }
            if let value = self[key] as? NSNumber { return value.stringValue }
        }
        return ""
    }

    func object(_ key: String) -> JSON { self[key] as? JSON ?? [:] }
    func rows(_ key: String) -> [JSON] { self[key] as? [JSON] ?? [] }
    func flag(_ key: String, default fallback: Bool = false) -> Bool {
        if let value = self[key] as? Bool { return value }
        switch text(key).lowercased() {
        case "true", "1", "y": return true
        case "false", "0", "n": return false
        default: return fallback
        }
    }
}

enum HTTP {
    static func url(_ address: String, _ query: [String: String] = [:]) throws -> URL {
        guard var parts = URLComponents(string: address), parts.scheme == "https",
              parts.host != nil, parts.user == nil, parts.password == nil else {
            throw DiaryError.message("Укажите корректный HTTPS-адрес.")
        }
        if !query.isEmpty { parts.percentEncodedQuery = form(query) }
        guard let url = parts.url else { throw DiaryError.message("Некорректный адрес.") }
        return url
    }

    static func form(_ fields: [String: String]) -> String {
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return fields.sorted(by: { $0.key < $1.key }).map { key, value in
            (key.addingPercentEncoding(withAllowedCharacters: safe) ?? "") + "=" +
            (value.addingPercentEncoding(withAllowedCharacters: safe) ?? "")
        }.joined(separator: "&")
    }

    private final class Redirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            let url = request.url
            let origin = task.originalRequest?.url
            completionHandler(url?.scheme == "https" && url?.host == origin?.host && url?.port == origin?.port ? request : nil)
        }
    }

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 30
        return URLSession(configuration: configuration, delegate: Redirects(), delegateQueue: nil)
    }()

    static func request(_ address: String, query: [String: String] = [:], method: String = "GET",
                        headers: [String: String] = [:], json: Any? = nil,
                        form encoded: [String: String]? = nil) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: try url(address, query))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        headers.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        if let json {
            request.httpBody = try JSONSerialization.data(withJSONObject: json)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        } else if let encoded {
            request.httpBody = Data(form(encoded).utf8)
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw DiaryError.message("Неизвестный ответ сервера.") }
        return (data, http)
    }

    static func checked(_ result: (Data, HTTPURLResponse)) throws -> Data {
        guard (200..<300).contains(result.1.statusCode) else { throw DiaryError.http(result.1.statusCode) }
        return result.0
    }

    static func decode(_ data: Data) throws -> Any {
        do { return try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) }
        catch { throw DiaryError.message("Сервер вернул ответ в неожиданном формате.") }
    }

    static func object(_ data: Data) throws -> JSON {
        guard let object = try decode(data) as? JSON else { throw DiaryError.message("Ожидался объект JSON.") }
        return object
    }

    static func rows(_ value: Any, keys: [String]) throws -> [JSON] {
        if let rows = value as? [JSON] { return rows }
        if let root = value as? JSON {
            let containers = ["payload", "data", "response", "items", "result"]
            for key in keys + containers {
                if let rows = root[key] as? [JSON] { return rows }
            }
            for container in containers {
                for key in keys + containers {
                    if let rows = root.object(container)[key] as? [JSON] { return rows }
                }
            }
        }
        throw DiaryError.message("В ответе сервера отсутствует список данных.")
    }

    static func validToken(_ token: String) -> Bool {
        let claims = jwt(token)
        guard !claims.isEmpty else { return false }
        let expires = Double(claims.text("exp")) ?? 0
        return expires == 0 || Date.now.timeIntervalSince1970 < expires
    }

    static func jwt(_ token: String) -> JSON {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return [:] }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload) else { return [:] }
        return (try? object(data)) ?? [:]
    }
}

enum SchoolRegion: String, Codable, Identifiable, CaseIterable {
    case gosuslugi, mosreg, moscow
    var id: String { rawValue }
    var title: String {
        switch self {
        case .gosuslugi: return "Госуслуги Моя школа"
        case .mosreg: return "Московская область"
        case .moscow: return "Москва (МЭШ)"
        }
    }
    var base: String {
        switch self {
        case .gosuslugi: return "https://www.gosuslugi.ru"
        case .mosreg: return "https://authedu.mosreg.ru"
        case .moscow: return "https://school.mos.ru"
        }
    }
    var website: URL {
        URL(string: self == .mosreg ? "https://myschool.mosreg.ru/" : base)!
    }
    func trusts(_ host: String) -> Bool {
        let domains: [String]
        switch self {
        case .gosuslugi: domains = ["gosuslugi.ru"]
        case .mosreg: domains = ["gosuslugi.ru", "mosreg.ru"]
        case .moscow: domains = ["mos.ru", "gosuslugi.ru"]
        }
        return domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}

struct SchoolSession: Codable, Equatable {
    var region: SchoolRegion
    var access = ""
    var refresh = ""
    var profileID = ""
    var esia: [String: String] = [:]
}

struct SchoolLogin {
    var region: SchoolRegion
    var url: URL
    var state = ""
    var verifier = ""
    var esia: [String: String] = [:]

    static let esiaBase = "https://esia.gosuslugi.ru"
    static let scope = "http://esia.gosuslugi.ru/usr_inf?mode=w http://esia.gosuslugi.ru/usr_sec?mode=w"
    static let regionalCallback = "dnevnik-myschool://authRegionRedirect"
    static let esiaCallback = "gosuslugi-school://delegatedauth"
    static let tokenRedirect = "https://www.gosuslugi.ru/tut-nichego-net"
    static let epguHeaders = ["User-Agent": "mp_gosuslugi_android_school/5.3.0.486"]
    static let model = "iPhone"

    static func begin(_ region: SchoolRegion) async throws -> SchoolLogin {
        switch region {
        case .moscow: return SchoolLogin(region: region, url: region.website)
        case .mosreg:
            let state = UUID().uuidString
            let url = try HTTP.url(region.base + "/v3/auth/esia/login", ["redirect_url": regionalCallback, "state": state])
            return SchoolLogin(region: region, url: url, state: state)
        case .gosuslugi:
            let device = UUID().uuidString
            let ent: JSON = ["persistent": ["device_id": device], "rnd_id": UUID().uuidString,
                             "app_name": "MP_SCHOOL", "phone_model": model, "os_type": "android", "os_version": "14"]
            let instance = try JSONSerialization.data(withJSONObject: ent).base64EncodedString()
            _ = try? await HTTP.request(esiaBase + "/esia-rs/api/public/v1/trm/ping", query: ["deviceId": instance], headers: epguHeaders)
            let sign = try HTTP.object(HTTP.checked(await HTTP.request(region.base + "/auth-provider/mobile/sign",
                method: "POST", headers: epguHeaders, json: ["scope": scope, "client_id": "PGU"])))
            let state = sign.text("stateMarker")
            let secret = sign.text("secret")
            let time = sign.text("time")
            guard !state.isEmpty, !secret.isEmpty, !time.isEmpty else {
                throw DiaryError.message("Госуслуги не выдали параметры входа.")
            }
            func base64URL(_ data: Data) -> String {
                data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
                    .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
            }
            let verifier = base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }))
            let input = Data(verifier.utf8)
            var hash = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
            input.withUnsafeBytes { bytes in
                _ = CC_SHA256(bytes.baseAddress, CC_LONG(bytes.count), &hash)
            }
            let digest = base64URL(Data(hash))
            let url = try HTTP.url(esiaBase + "/aas/oauth2/fc", [
                "client_id": "PGU", "client_secret": secret, "redirect_uri": esiaCallback, "scope": scope,
                "response_type": "fat_code", "state": state, "timestamp": time, "code_challenge": digest,
                "code_challenge_method": "S256", "instanceId": instance
            ])
            return SchoolLogin(region: region, url: url, state: state, verifier: verifier,
                               esia: ["dev": device, "ent": instance, "sec": secret, "tm": time, "st": state])
        }
    }

    func accepts(_ callback: URL) -> Bool {
        let expected = URL(string: region == .gosuslugi ? Self.esiaCallback : Self.regionalCallback)
        return region != .moscow && callback.scheme == expected?.scheme &&
            callback.host?.lowercased() == expected?.host?.lowercased()
    }

    func finish(_ callback: URL) async throws -> SchoolSession {
        guard accepts(callback) else { throw DiaryError.message("Неизвестный адрес завершения входа.") }
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func parameter(_ key: String) -> String? { items.first(where: { $0.name == key })?.value }
        guard parameter("error") == nil else { throw DiaryError.message("Сервис отклонил вход.") }
        guard parameter("state") == nil || parameter("state") == state else {
            throw DiaryError.message("Параметры сеанса входа изменились. Начните вход заново.")
        }
        guard let code = parameter("fat_code") ?? parameter("code"), !code.isEmpty else {
            throw DiaryError.message("Нет кода входа в ответе сервиса.")
        }
        if region == .gosuslugi {
            let token = try await Self.exchangeESIA(esia, fields: [
                "fat_code": code, "grant_type": "fat_code", "terminal_name": Self.model,
                "terminal_type": "Android", "code_verifier": verifier
            ])
            return try await Self.saveESIA(esia, token: token)
        }
        let data = try HTTP.checked(await HTTP.request(region.base + "/v3/auth/token", query: ["code": code, "state": state]))
        return try Self.regionalSession(region, value: HTTP.decode(data))
    }

    static func regionalSession(_ region: SchoolRegion, value: Any, previous: SchoolSession? = nil) throws -> SchoolSession {
        let root = value as? JSON ?? [:]
        let payload = root.object("user_authentication_for_mobile_response")
        let fields = payload.isEmpty ? root : payload
        let token = (value as? String) ?? fields.text("mesh_access_token", "token", "access_token", "auth_token")
        guard !token.isEmpty else { throw DiaryError.message("Сервис не вернул токен входа.") }
        return SchoolSession(region: region, access: token,
            refresh: fields.text("mesh_refresh_token", "refresh_token", "refreshToken").or(previous?.refresh ?? ""),
            profileID: fields.text("profile_id").or(previous?.profileID ?? ""))
    }

    static func exchangeESIA(_ context: [String: String], fields: [String: String]) async throws -> JSON {
        let parameters = ["client_id": "PGU", "client_secret": context["sec"] ?? "", "scope": scope,
                          "state": context["st"] ?? "", "timestamp": context["tm"] ?? "", "instanceId": context["ent"] ?? "",
                          "redirect_uri": tokenRedirect, "token_type": "Bearer"].merging(fields) { _, value in value }
        return try HTTP.object(HTTP.checked(await HTTP.request(esiaBase + "/aas/oauth2/te",
            method: "POST", headers: epguHeaders, form: parameters)))
    }

    static func saveESIA(_ context: [String: String], token: JSON) async throws -> SchoolSession {
        let access = token.text("access_token")
        let oid = token.text("oid").or(HTTP.jwt(access).text("urn:esia:sbj_id", "sub")).or(context["u"] ?? "")
        let refresh = token.text("refresh_token").or(context["rt"] ?? "")
        guard !access.isEmpty, !oid.isEmpty else { throw DiaryError.message("Нет данных сессии Госуслуг.") }
        let saved = try HTTP.object(HTTP.checked(await HTTP.request(SchoolRegion.gosuslugi.base + "/auth-provider/mobile/saveToken",
            method: "POST", headers: epguHeaders, json: [
                "id": context["dev"] ?? "", "userId": oid, "name": model, "expires": Int(token.text("expires_in")) ?? 3600,
                "accessToken": access, "type": "Android", "refreshToken": refresh, "entToken": context["ent"] ?? ""
            ])))
        let sessionID = saved.text("sessionId")
        guard !sessionID.isEmpty else { throw DiaryError.message("Госуслуги не создали сессию.") }
        var result = context
        result["u"] = oid
        result["sp"] = sessionID
        result["acc"] = saved.text("accessToken").or(access)
        result["rt"] = refresh
        return SchoolSession(region: .gosuslugi, esia: result)
    }
}

final class SchoolAPI {
    private(set) var session: SchoolSession

    init(session: SchoolSession) { self.session = session }

    private func refresh() async throws {
        if session.region == .gosuslugi {
            let current = session.esia
            let result = try? await HTTP.request(session.region.base + "/auth-provider/mobile/v2/createSession",
               method: "POST", headers: SchoolLogin.epguHeaders, json: [
                   "userId": current["u"] ?? "", "accessToken": current["acc"] ?? "", "entToken": current["ent"] ?? "",
                   "id": current["dev"] ?? "", "name": SchoolLogin.model, "type": "Android"
               ])
            if let result, let data = try? HTTP.checked(result), let answer = try? HTTP.object(data),
               !answer.text("sessionId").isEmpty {
                session.esia["sp"] = answer.text("sessionId")
                session.esia["acc"] = answer.text("accessToken").or(current["acc"] ?? "")
                return
            }
            guard let refresh = current["rt"], !refresh.isEmpty else { throw DiaryError.http(401) }
            let token = try await SchoolLogin.exchangeESIA(current, fields: ["grant_type": "refresh_token", "refresh_token": refresh])
            session = try await SchoolLogin.saveESIA(current, token: token)
        } else {
            guard !session.refresh.isEmpty else { throw DiaryError.http(401) }
            let data = try HTTP.checked(await HTTP.request(session.region.base + "/v3/token/refresh",
                method: "POST", form: ["refresh_token": session.refresh]))
            let value = (try? HTTP.decode(data)) ?? (String(data: data, encoding: .utf8) ?? "").clean
            session = try SchoolLogin.regionalSession(session.region, value: value, previous: session)
        }
    }

    func call(_ path: String, query: [String: String] = [:], profile: String = "",
              student: String = "", mobile: Bool = false, calendar: Bool = false,
              body: Any? = nil, allowPending: Bool = false) async throws -> Any {
        func send() async throws -> (Data, HTTPURLResponse) {
            var headers: [String: String]
            if session.region == .gosuslugi {
                headers = SchoolLogin.epguHeaders
                let esia = session.esia
                headers["Cookie"] = ["u=\(esia["u"] ?? "")", "sp_session=\(esia["sp"] ?? "")", "acc_t=\(esia["acc"] ?? "")"].joined(separator: "; ")
            } else {
                headers = ["Authorization": "Bearer " + session.access, "X-mes-subsystem": mobile ? "familymp" : "familyweb",
                           "Accept-Language": "ru"]
                if !profile.isEmpty { headers["Profile-Id"] = profile }
                if mobile {
                    headers["client-type"] = "diary-mobile"
                    headers["x-row-limit"] = profile.isEmpty ? "" : String(profile.compactMap(\.wholeNumberValue).reduce(0, +))
                    if session.region == .moscow { headers["X-Mes-RoleId"] = "1" }
                } else {
                    headers["Auth-Token"] = session.access
                    headers["Profile-Type"] = "student"
                }
                if calendar {
                    headers["x-mes-role"] = "student"
                    headers["Cookie"] = "auth_token=\(session.access); student_id=\(student)"
                }
            }
            return try await HTTP.request(session.region.base + path, query: query, method: body == nil ? "GET" : "POST", headers: headers, json: body)
        }
        var response = try await send()
        if [401, 403].contains(response.1.statusCode) {
            try await refresh()
            response = try await send()
        }
        if session.region == .gosuslugi, let url = response.1.url {
            let fields = response.1.allHeaderFields.reduce(into: [String: String]()) { result, field in
                if let name = field.key as? String, let value = field.value as? String { result[name] = value }
            }
            for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: url) where !cookie.value.isEmpty {
                if cookie.name == "sp_session" { session.esia["sp"] = cookie.value }
                if cookie.name == "acc_t" { session.esia["acc"] = cookie.value }
            }
        }
        if allowPending && response.1.statusCode == 202 { return NSNull() }
        let data = try HTTP.checked(response)
        return data.isEmpty ? [:] as JSON : try HTTP.decode(data)
    }

    func sync(today: Int) async throws -> (SchoolSnapshot, [SchoolHomework]) {
        if session.region == .gosuslugi { return try await syncESIA(today: today) }
        return try await syncRegional(today: today)
    }
}
