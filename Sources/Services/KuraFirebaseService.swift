import Foundation

struct KuraFirebaseSession: Codable, Equatable {
    var uid: String
    var idToken: String
    var refreshToken: String
    var displayName: String
    var email: String
    var provider: String
}

struct KuraFirebaseCloudDoc {
    var gasUrl: String?
    var gasPin: String?
    var sheetSyncEnabled: Bool?
    var kuraStateJSON: String?
    var updatedAt: String?
}

final class KuraFirebaseService {
    static let shared = KuraFirebaseService()

    let apiKey: String
    let projectId: String
    let clientId: String
    let reversedClientId: String

    private init() {
        var dict: [String: Any] = [:]
        if let url = Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist"),
           let data = try? Data(contentsOf: url),
           let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
            dict = plist
        }
        self.apiKey = (dict["API_KEY"] as? String) ?? "AIzaSyBMm6-cMWtHbFXcn8bl8vHGjyWRGMnaDcw"
        self.projectId = (dict["PROJECT_ID"] as? String) ?? "kura-finance"
        self.clientId = (dict["CLIENT_ID"] as? String) ?? "649348467159-244r67pl19ke4plt5c3afmvepd4j00fp.apps.googleusercontent.com"
        self.reversedClientId = (dict["REVERSED_CLIENT_ID"] as? String) ?? "com.googleusercontent.apps.649348467159-244r67pl19ke4plt5c3afmvepd4j00fp"
    }

    // MARK: - Firebase Auth (Google ID Token -> Firebase Session)

    func signInWithGoogle(idToken: String?, accessToken: String, fallbackName: String, fallbackEmail: String) async throws -> KuraFirebaseSession {
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=\(apiKey)")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 20

        var postParts: [String] = ["providerId=google.com"]
        if let idToken, !idToken.isEmpty {
            postParts.append("id_token=\(idToken)")
        } else {
            postParts.append("access_token=\(accessToken)")
        }

        let body: [String: Any] = [
            "postBody": postParts.joined(separator: "&"),
            "requestUri": "http://localhost",
            "returnIdpCredential": true,
            "returnSecureToken": true
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, _) = try await URLSession.shared.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "KuraFirebase", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid Firebase Auth response"])
        }
        if let err = json["error"] as? [String: Any], let msg = err["message"] as? String {
            throw NSError(domain: "KuraFirebase", code: -2, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        guard let uid = json["localId"] as? String,
              let fbIdToken = json["idToken"] as? String,
              let refresh = json["refreshToken"] as? String else {
            throw NSError(domain: "KuraFirebase", code: -3, userInfo: [NSLocalizedDescriptionKey: "Missing Firebase token"])
        }
        let email = (json["email"] as? String) ?? fallbackEmail
        let displayName = (json["displayName"] as? String) ?? (json["fullName"] as? String) ?? fallbackName
        return KuraFirebaseSession(
            uid: uid,
            idToken: fbIdToken,
            refreshToken: refresh,
            displayName: displayName.isEmpty ? (email.components(separatedBy: "@").first ?? "Kura User") : displayName,
            email: email,
            provider: "google"
        )
    }

    // MARK: - Firebase Auth (Email + Password)

    func signInWithEmail(email: String, password: String, isSignUp: Bool, displayName: String) async throws -> KuraFirebaseSession {
        let endpoint = isSignUp ? "accounts:signUp" : "accounts:signInWithPassword"
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/\(endpoint)?key=\(apiKey)")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 20

        let body: [String: Any] = [
            "email": email,
            "password": password,
            "returnSecureToken": true
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, _) = try await URLSession.shared.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "KuraFirebase", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid response"])
        }
        if let err = json["error"] as? [String: Any], let msg = err["message"] as? String {
            throw NSError(domain: "KuraFirebase", code: -2, userInfo: [NSLocalizedDescriptionKey: friendlyAuthError(msg)])
        }
        guard let uid = json["localId"] as? String,
              let fbIdToken = json["idToken"] as? String,
              let refresh = json["refreshToken"] as? String else {
            throw NSError(domain: "KuraFirebase", code: -3, userInfo: [NSLocalizedDescriptionKey: "Authentication failed"])
        }
        let resolvedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ((json["displayName"] as? String) ?? (email.components(separatedBy: "@").first ?? "Kura User"))
            : displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        return KuraFirebaseSession(
            uid: uid,
            idToken: fbIdToken,
            refreshToken: refresh,
            displayName: resolvedName,
            email: email,
            provider: "email"
        )
    }

    // MARK: - Refresh Token

    func refreshSession(_ session: KuraFirebaseSession) async throws -> KuraFirebaseSession {
        let url = URL(string: "https://securetoken.googleapis.com/v1/token?key=\(apiKey)")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 15
        var comps = URLComponents()
        comps.queryItems = [
            URLQueryItem(name: "grant_type", value: "refresh_token"),
            URLQueryItem(name: "refresh_token", value: session.refreshToken)
        ]
        req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)

        let (data, _) = try await URLSession.shared.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let newToken = json["id_token"] as? String, !newToken.isEmpty else {
            throw NSError(domain: "KuraFirebase", code: -4, userInfo: [NSLocalizedDescriptionKey: "Session expired"])
        }
        var updated = session
        updated.idToken = newToken
        if let newRef = json["refresh_token"] as? String, !newRef.isEmpty {
            updated.refreshToken = newRef
        }
        return updated
    }

    // MARK: - Firestore REST API (users/{uid} — compatible with kura-v4!)

    func fetchUserCloudDoc(uid: String, idToken: String) async throws -> KuraFirebaseCloudDoc? {
        let url = URL(string: "https://firestore.googleapis.com/v1/projects/\(projectId)/databases/(default)/documents/users/\(uid)")!
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 20

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode == 404 {
            return nil
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let err = json["error"] as? [String: Any], let msg = err["message"] as? String {
            throw NSError(domain: "KuraFirestore", code: -5, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        let fields = (json["fields"] as? [String: Any]) ?? [:]
        func strField(_ keys: [String]) -> String? {
            for k in keys {
                if let obj = fields[k] as? [String: Any], let s = obj["stringValue"] as? String, !s.isEmpty {
                    return s
                }
            }
            return nil
        }
        func boolField(_ key: String) -> Bool? {
            if let obj = fields[key] as? [String: Any], let b = obj["booleanValue"] as? Bool {
                return b
            }
            return nil
        }

        return KuraFirebaseCloudDoc(
            gasUrl: strField(["gasUrl", "apiUrl"]),
            gasPin: strField(["gasPin", "apiPin"]),
            sheetSyncEnabled: boolField("sheetSyncEnabled"),
            kuraStateJSON: strField(["kuraStateJSON"]),
            updatedAt: strField(["updatedAt"])
        )
    }

    func saveUserCloudDoc(
        uid: String,
        idToken: String,
        gasUrl: String,
        gasPin: String,
        sheetSyncEnabled: Bool,
        stateJSON: String?
    ) async throws {
        var maskPaths = ["gasUrl", "apiUrl", "gasPin", "apiPin", "sheetSyncEnabled", "updatedAt"]
        var fields: [String: Any] = [
            "gasUrl": ["stringValue": gasUrl],
            "apiUrl": ["stringValue": gasUrl],
            "gasPin": ["stringValue": gasPin],
            "apiPin": ["stringValue": gasPin],
            "sheetSyncEnabled": ["booleanValue": sheetSyncEnabled],
            "updatedAt": ["stringValue": ISO8601DateFormatter().string(from: Date())]
        ]
        if let stateJSON, !stateJSON.isEmpty {
            maskPaths.append("kuraStateJSON")
            fields["kuraStateJSON"] = ["stringValue": stateJSON]
        }

        var comps = URLComponents(string: "https://firestore.googleapis.com/v1/projects/\(projectId)/databases/(default)/documents/users/\(uid)")!
        comps.queryItems = maskPaths.map { URLQueryItem(name: "updateMask.fieldPaths", value: $0) }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "PATCH"
        req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 25
        req.httpBody = try JSONSerialization.data(withJSONObject: ["fields": fields])

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            let msg = ((try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? [String: Any])?["message"] as? String ?? "Firestore save error (\(http.statusCode))"
            throw NSError(domain: "KuraFirestore", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: msg])
        }
    }

    private func friendlyAuthError(_ code: String) -> String {
        switch code {
        case "EMAIL_EXISTS": return "อีเมลนี้ถูกสมัครใช้งานแล้ว กรุณากดเข้าสู่ระบบ"
        case "INVALID_LOGIN_CREDENTIALS", "EMAIL_NOT_FOUND", "INVALID_PASSWORD": return "อีเมลหรือรหัสผ่านไม่ถูกต้อง"
        case "WEAK_PASSWORD : Password should be at least 6 characters": return "รหัสผ่านต้องมีอย่างน้อย 6 ตัวอักษร"
        default: return code
        }
    }
}
