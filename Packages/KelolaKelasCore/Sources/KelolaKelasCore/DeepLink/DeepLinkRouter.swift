import Foundation

public enum AppRoute: Equatable, Sendable {
    case resetPassword(token: String)
    case invitation(token: String)
    case catalogClass(classId: String)
    case tenantPublic(tenantId: String)
    case parentEnrollments(enrollmentId: String?)
    case parentChat(conversationId: String?)

    public var requiresAuthentication: Bool {
        switch self {
        case .resetPassword, .invitation, .catalogClass, .tenantPublic:
            return false
        case .parentEnrollments, .parentChat:
            return true
        }
    }
}

public enum DeepLinkParser {
    public static let allowedHosts: Set<String> = [
        "www.kelolakelas.com",
        "kelolakelas.com",
    ]
    public static let customScheme = "kelolakelas"

    public static func parse(_ url: URL) -> AppRoute? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }

        let scheme = components.scheme?.lowercased() ?? ""
        let path: String
        if scheme == "https" || scheme == "http" {
            guard let host = components.host?.lowercased(), allowedHosts.contains(host) else {
                return nil
            }
            path = components.path
        } else if scheme == customScheme {
            let hostPart = components.host.map { "/\($0)" } ?? ""
            path = hostPart + components.path
        } else {
            return nil
        }

        let segments = path.split(separator: "/").map(String.init)
        let query = Dictionary(
            (components.queryItems ?? []).compactMap { item in
                item.value.map { (item.name, $0) }
            },
            uniquingKeysWith: { _, latest in latest }
        )

        if segments == ["reset-password"], let token = nonEmpty(query["token"]) {
            return .resetPassword(token: token)
        }

        if segments.count == 2, segments[0] == "invitations" {
            if segments[1] == "accept" || segments[1] == "verify", let token = nonEmpty(query["token"]) {
                return .invitation(token: token)
            }
            if let token = nonEmpty(segments[1]), segments[1] != "accept", segments[1] != "verify" {
                return .invitation(token: token)
            }
        }

        if segments == ["invitations"], let token = nonEmpty(query["token"]) {
            return .invitation(token: token)
        }

        if segments.count == 2, segments[0] == "kelas", let classId = nonEmpty(segments[1]) {
            return .catalogClass(classId: classId)
        }

        if segments.count == 2, segments[0] == "tenant", let tenantId = nonEmpty(segments[1]) {
            return .tenantPublic(tenantId: tenantId)
        }

        if segments == ["dashboard", "parent", "enrollments"] {
            return .parentEnrollments(enrollmentId: nonEmpty(query["enrollment_id"] ?? query["id"]))
        }

        if segments == ["dashboard", "parent", "chat"] {
            return .parentChat(conversationId: nonEmpty(query["conversation_id"] ?? query["conversation"] ?? query["id"]))
        }

        return nil
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}

@MainActor
public final class DeepLinkRouter: ObservableObject {
    @Published public private(set) var activeRoute: AppRoute?
    @Published public private(set) var pendingProtectedRoute: AppRoute?

    public init() {}

    @discardableResult
    public func handle(_ url: URL, isAuthenticated: Bool) -> Bool {
        guard let route = DeepLinkParser.parse(url) else {
            return false
        }
        if !route.requiresAuthentication || isAuthenticated {
            activeRoute = route
            pendingProtectedRoute = nil
        } else {
            pendingProtectedRoute = route
        }
        return true
    }

    public func consumePendingRouteIfAuthenticated() {
        if let pending = pendingProtectedRoute {
            activeRoute = pending
            pendingProtectedRoute = nil
        }
    }

    public func clearActiveRoute() {
        activeRoute = nil
    }

    public func clearAll() {
        activeRoute = nil
        pendingProtectedRoute = nil
    }
}
