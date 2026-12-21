import Foundation

/// A push's target: its `path`, checked like a widget tap's, else Due soon (spec PR-3). A push never loads a foreign site.
public enum PushLink {
    public static func path(userInfo: [AnyHashable: Any]) -> String {
        (userInfo["path"] as? String).flatMap(AppLink.safe) ?? "/"
    }
}

/// Money's `/native/devices` (Money's `docs/api.md`): builds the request and reads the answer; sending it with the web
/// view's cookies is the app's job.
public struct NativeAPI: Sendable {
    public enum Environment: String, Sendable { case sandbox, production }

    /// What came of a send; the status code is for the log.
    public enum Result: Equatable, Sendable {
        case ok
        /// Network error, 5xx, 401, 403 or a redirect (the sign-in is missing): the next signed-in page load tries again.
        case retry(Int?)
        /// Money refused it (404, 422, any other 4xx): sending it again can't help, so nothing retries until the next launch.
        case rejected(Int)
    }

    public let base: URL

    public init(base: URL) { self.base = base }

    public func registerDevice(token: Data, environment: Environment) -> URLRequest {
        var request = URLRequest(url: URL(string: "/native/devices", relativeTo: base)!.absoluteURL, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = ["apns_token": token.hex, "environment": environment.rawValue]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body, options: .sortedKeys)
        return request
    }

    /// Redirects are not followed, so a redirect to the Login arrives as a 3xx.
    public func classify(_ response: HTTPURLResponse?) -> Result {
        guard let status = response?.statusCode else { return .retry(nil) }
        switch status {
        case 200..<300: return .ok
        case 401, 403: return .retry(status)
        case 400..<500: return .rejected(status)
        default: return .retry(status)
        }
    }
}

extension Data {
    /// APNs tokens as lowercase hex, the form APNs providers send them in.
    public var hex: String { map { String(format: "%02x", $0) }.joined() }
}

/// Coordinates notification permission, APNs registration and the serialized `POST /native/devices` (spec PR-1, PR-2).
public struct DeviceRegistration: Equatable, Sendable {
    public enum AuthorizationStatus: Equatable, Sendable { case notDetermined, authorized, other }

    public enum Action: Equatable, Sendable {
        case none
        case askPermission
        case registerForAPNs
        case send(Data)
    }

    private var token: Data?
    private var rejected: Data?
    private var askingPermission = false
    private var inFlight = false
    private var acknowledged: Data?

    public init() {}

    /// A page rendered signed in (a token only exists after this asked for one). Asks for permission while undecided; registers with APNs on every load while
    /// authorized without a token (iOS may answer neither callback while offline); else sends a token not yet
    /// acknowledged.
    public mutating func signedInPageLoaded(_ status: AuthorizationStatus) -> Action {
        switch status {
        case .notDetermined:
            guard !askingPermission else { return .none }
            askingPermission = true
            return .askPermission
        case .authorized where token == nil:
            return .registerForAPNs
        case .authorized, .other:
            return beginSend().map(Action.send) ?? .none
        }
    }

    /// The permission prompt ended. True when the caller should register with APNs.
    public mutating func permissionFinished(granted: Bool) -> Bool {
        askingPermission = false
        return granted && token == nil
    }

    public mutating func didReceive(token: Data) -> Data? {
        self.token = token
        return beginSend()
    }

    /// A send ended. On success the follow-up if the token changed meanwhile; on `.retry` nil, tried again on the next
    /// load; on `.rejected` nil, and that token isn't sent again (a rotated one is).
    public mutating func sendFinished(_ sent: Data, _ result: NativeAPI.Result) -> Data? {
        inFlight = false
        switch result {
        case .ok: acknowledged = sent
        case .retry: return nil
        case .rejected: rejected = sent
        }
        return beginSend()
    }

    private mutating func beginSend() -> Data? {
        guard !inFlight, let token, token != acknowledged, token != rejected else { return nil }
        inFlight = true
        return token
    }
}
