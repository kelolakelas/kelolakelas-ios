import Foundation

public enum WsConnectionState: Sendable, Equatable {
    case disconnected
    case connecting
    case connected
    case fallbackPolling
}

public protocol ChatWebSocketConnection: Sendable {
    func close()
}

public protocol ChatWebSocketTransport: Sendable {
    func connect(
        url: URL,
        onEvent: @escaping @Sendable (WsEventDTO) -> Void,
        onClose: @escaping @Sendable (Int) -> Void
    ) -> ChatWebSocketConnection
}

public final class URLSessionWebSocketConnection: ChatWebSocketConnection, @unchecked Sendable {
    private let task: URLSessionWebSocketTask
    init(task: URLSessionWebSocketTask) { self.task = task }
    public func close() { task.cancel(with: .normalClosure, reason: nil) }
}

public final class URLSessionChatWebSocketTransport: ChatWebSocketTransport, @unchecked Sendable {
    private let session: URLSession
    public init(session: URLSession = .shared) { self.session = session }

    public func connect(
        url: URL,
        onEvent: @escaping @Sendable (WsEventDTO) -> Void,
        onClose: @escaping @Sendable (Int) -> Void
    ) -> ChatWebSocketConnection {
        var request = URLRequest(url: url)
        request.setValue(nil, forHTTPHeaderField: "Origin")
        let task = session.webSocketTask(with: request)
        task.resume()
        Self.receiveNext(task: task, onEvent: onEvent, onClose: onClose)
        return URLSessionWebSocketConnection(task: task)
    }

    private static func receiveNext(
        task: URLSessionWebSocketTask,
        onEvent: @escaping @Sendable (WsEventDTO) -> Void,
        onClose: @escaping @Sendable (Int) -> Void
    ) {
        task.receive { result in
            switch result {
            case .success(let message):
                let data: Data?
                switch message {
                case .string(let text): data = Data(text.utf8)
                case .data(let raw): data = raw
                @unknown default: data = nil
                }
                if let data, let event = try? JSONDecoder().decode(WsEventDTO.self, from: data) {
                    onEvent(event)
                }
                receiveNext(task: task, onEvent: onEvent, onClose: onClose)
            case .failure:
                onClose(task.closeCode.rawValue)
            }
        }
    }
}

/// Foreground/background-aware ticketed WebSocket manager with exponential backoff reconnect and REST polling fallback.
public actor ChatWebSocketManager {
    private let apiBaseURL: URL
    private let mintTicket: @Sendable () async throws -> String
    private let restCatchUp: @Sendable () async -> Void
    private let transport: ChatWebSocketTransport
    private let onEvent: @Sendable (WsEventDTO) -> Void
    private let maxReconnectAttempts: Int
    private let baseReconnectDelaySeconds: Double
    private let fallbackPollIntervalSeconds: Double

    private var activeConnection: ChatWebSocketConnection?
    private var inForeground = false
    private var consecutiveFailures = 0
    private var reconnectTask: Task<Void, Never>?
    private var pollingTask: Task<Void, Never>?
    public private(set) var connectionState: WsConnectionState = .disconnected

    public init(
        apiBaseURL: URL,
        mintTicket: @escaping @Sendable () async throws -> String,
        restCatchUp: @escaping @Sendable () async -> Void,
        transport: ChatWebSocketTransport = URLSessionChatWebSocketTransport(),
        onEvent: @escaping @Sendable (WsEventDTO) -> Void,
        maxReconnectAttempts: Int = 3,
        baseReconnectDelaySeconds: Double = 1.0,
        fallbackPollIntervalSeconds: Double = 10.0
    ) {
        self.apiBaseURL = apiBaseURL
        self.mintTicket = mintTicket
        self.restCatchUp = restCatchUp
        self.transport = transport
        self.onEvent = onEvent
        self.maxReconnectAttempts = maxReconnectAttempts
        self.baseReconnectDelaySeconds = baseReconnectDelaySeconds
        self.fallbackPollIntervalSeconds = fallbackPollIntervalSeconds
    }

    public func onForeground() async {
        inForeground = true
        consecutiveFailures = 0
        cancelBackgroundTasks()
        await restCatchUp()
        await connectFreshTicket()
    }

    public func onBackground() {
        inForeground = false
        cancelBackgroundTasks()
        closeInternal()
    }

    public func teardown() {
        inForeground = false
        consecutiveFailures = 0
        cancelBackgroundTasks()
        closeInternal()
    }

    public func buildWebSocketURL(ticket: String) -> URL? {
        guard var components = URLComponents(url: apiBaseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.scheme = (components.scheme?.lowercased() == "https") ? "wss" : "ws"
        components.path = "/api/v1/chat/ws"
        components.queryItems = [URLQueryItem(name: "ticket", value: ticket)]
        return components.url
    }

    private func connectFreshTicket() async {
        guard inForeground else { return }
        activeConnection?.close()
        activeConnection = nil
        connectionState = .connecting

        guard let ticket = try? await mintTicket(), !ticket.isEmpty, let url = buildWebSocketURL(ticket: ticket) else {
            handleFailure()
            return
        }
        guard inForeground else { return }

        let eventCallback = onEvent
        activeConnection = transport.connect(
            url: url,
            onEvent: eventCallback,
            onClose: { [weak self] _ in
                Task { await self?.handleSocketClosed() }
            }
        )
        consecutiveFailures = 0
        pollingTask?.cancel()
        pollingTask = nil
        connectionState = .connected
    }

    private func handleSocketClosed() {
        activeConnection = nil
        if !inForeground {
            connectionState = .disconnected
        } else {
            handleFailure()
        }
    }

    private func handleFailure() {
        consecutiveFailures += 1
        if consecutiveFailures >= maxReconnectAttempts {
            connectionState = .fallbackPolling
            startFallbackPollingIfNeeded()
        } else {
            connectionState = .disconnected
            scheduleReconnect(attempt: consecutiveFailures)
        }
    }

    private func scheduleReconnect(attempt: Int) {
        guard inForeground else { return }
        reconnectTask?.cancel()
        let multiplier = Double(1 << min(attempt - 1, 4))
        let delayNanos = UInt64(max(0.05, baseReconnectDelaySeconds * multiplier) * 1_000_000_000)
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            guard !Task.isCancelled else { return }
            await self?.connectFreshTicket()
        }
    }

    private func startFallbackPollingIfNeeded() {
        guard inForeground, pollingTask == nil else { return }
        let intervalNanos = UInt64(max(0.1, fallbackPollIntervalSeconds) * 1_000_000_000)
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: intervalNanos)
                guard !Task.isCancelled else { break }
                guard let self else { break }
                let active = await self.isPollingActive()
                if !active { break }
                await self.restCatchUp()
            }
        }
    }

    private func isPollingActive() -> Bool {
        inForeground && connectionState == .fallbackPolling
    }

    private func cancelBackgroundTasks() {
        reconnectTask?.cancel()
        reconnectTask = nil
        pollingTask?.cancel()
        pollingTask = nil
    }

    private func closeInternal() {
        activeConnection?.close()
        activeConnection = nil
        connectionState = .disconnected
    }
}
