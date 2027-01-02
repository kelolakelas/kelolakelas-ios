import Foundation

public enum PushDeepLinkTarget: Sendable, Equatable {
    case chatConversation(conversationId: String, tenantId: String?)
    case enrollmentDetail(enrollmentId: String?)
    case transactionDetail(transactionId: String?)
    case scheduleRequestDetail(requestId: String?, tenantId: String?)
}

public struct PendingDraft: Sendable, Equatable {
    public let text: String
    public let clientMessageId: String
}

@MainActor
public final class ChatController: ObservableObject {
    public static let maxUserMessageScalars = 2000

    @Published public private(set) var isLoading = false
    @Published public private(set) var isLoadingOlder = false
    @Published public private(set) var conversations: [ConversationDTO] = []
    @Published public private(set) var inboxPage = 1
    @Published public private(set) var hasMoreConversations = false
    @Published public private(set) var activeConversation: ConversationDTO?
    @Published public private(set) var messages: [ChatMessageDTO] = []
    @Published public private(set) var hasMoreOlderMessages = false
    @Published public private(set) var draftsByConversation: [String: PendingDraft] = [:]
    @Published public var errorMessage: String?

    private let api: APIClient
    private let idGenerator: () -> String
    private let pageSize = 50
    private let messagePageSize = 50

    public init(api: APIClient, idGenerator: @escaping () -> String = { UUID().uuidString }) {
        self.api = api
        self.idGenerator = idGenerator
    }

    public var totalUnreadCount: Int {
        conversations.reduce(0) { $0 + $1.unreadCount }
    }

    public var unreadBadgeText: String? {
        if totalUnreadCount <= 0 { return nil }
        if totalUnreadCount > 99 { return "99+" }
        return String(totalUnreadCount)
    }

    public var canComposeInActiveConversation: Bool {
        activeConversation?.isReadOnlyNotification == false
    }

    public func loadInbox(page: Int = 1) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let list = try await api.listConversations(page: page, pageSize: pageSize)
            if page <= 1 {
                conversations = list
            } else {
                var seen = Set(conversations.map(\.id))
                let appended = list.filter { seen.insert($0.id).inserted }
                conversations.append(contentsOf: appended)
            }
            inboxPage = page
            hasMoreConversations = list.count >= pageSize
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func loadMoreConversations() async {
        guard !isLoading, hasMoreConversations else { return }
        await loadInbox(page: inboxPage + 1)
    }

    public func openConversation(_ conversationId: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let conv = try await api.getConversation(id: conversationId)
            let rawMsgs = try await api.listMessages(conversationId: conversationId, limit: messagePageSize)
            activeConversation = conv
            messages = Self.sortChronological(rawMsgs)
            hasMoreOlderMessages = rawMsgs.count >= messagePageSize
            try? await api.markConversationRead(conversationId: conversationId)
            conversations = conversations.map { item in
                item.id == conversationId ? Self.copyConversation(item, unreadCount: 0) : item
            }
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func createOrOpenConversation(kind: String, subjectId: String? = nil) async -> Bool {
        isLoading = true
        errorMessage = nil
        do {
            let conv = try await api.createConversation(kind: kind, subjectId: subjectId)
            if !conversations.contains(where: { $0.id == conv.id }) {
                conversations.insert(conv, at: 0)
            }
            await openConversation(conv.id)
            return true
        } catch {
            isLoading = false
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func loadOlderMessages() async {
        guard let activeId = activeConversation?.id, let oldestId = messages.first?.id else { return }
        guard !isLoadingOlder, hasMoreOlderMessages else { return }
        isLoadingOlder = true
        errorMessage = nil
        defer { isLoadingOlder = false }
        do {
            let older = try await api.listMessages(conversationId: activeId, limit: messagePageSize, before: oldestId)
            messages = Self.mergeUniqueChronological(existing: messages, incoming: older)
            hasMoreOlderMessages = older.count >= messagePageSize
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func catchUpActiveConversation() async {
        let activeId = activeConversation?.id
        await loadInbox(page: 1)
        if let activeId, let fresh = try? await api.listMessages(conversationId: activeId, limit: messagePageSize) {
            messages = Self.mergeUniqueChronological(existing: messages, incoming: fresh)
        }
    }

    public func sendText(conversationId: String, rawText: String) async -> Bool {
        let conv = activeConversation ?? conversations.first(where: { $0.id == conversationId })
        if conv?.isReadOnlyNotification == true {
            errorMessage = "Pesan sistem tidak dapat dibalas."
            return false
        }
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let scalarCount = trimmed.unicodeScalars.count
        guard (1...Self.maxUserMessageScalars).contains(scalarCount) else {
            errorMessage = "Pesan harus antara 1 hingga 2000 karakter."
            return false
        }

        let existing = draftsByConversation[conversationId]
        let clientMessageId = (existing?.text == trimmed) ? existing!.clientMessageId : idGenerator()
        draftsByConversation[conversationId] = PendingDraft(text: trimmed, clientMessageId: clientMessageId)
        errorMessage = nil

        do {
            let saved = try await api.sendMessage(conversationId: conversationId, body: trimmed, clientMessageId: clientMessageId)
            messages = Self.mergeUniqueChronological(existing: messages, incoming: [saved])
            conversations = conversations.map { item in
                item.id == conversationId
                    ? Self.copyConversation(item, lastMessage: saved, lastMessageAt: saved.createdAt)
                    : item
            }
            draftsByConversation.removeValue(forKey: conversationId)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func applyWsEvent(_ event: WsEventDTO) {
        switch event.type {
        case "message.created":
            guard let msg = event.message else { return }
            let isActive = activeConversation?.id == event.conversationId
            if isActive {
                messages = Self.mergeUniqueChronological(existing: messages, incoming: [msg])
            }
            var found = false
            let updated = conversations.map { item -> ConversationDTO in
                guard item.id == event.conversationId else { return item }
                found = true
                return Self.copyConversation(
                    item,
                    lastMessage: msg,
                    lastMessageAt: msg.createdAt,
                    unreadCount: isActive ? 0 : item.unreadCount + 1
                )
            }
            if found {
                conversations = updated.sorted { lhs, rhs in
                    Self.parseTimestamp(lhs.lastMessageAt ?? lhs.createdAt) > Self.parseTimestamp(rhs.lastMessageAt ?? rhs.createdAt)
                }
            }
        case "conversation.read":
            conversations = conversations.map { item in
                item.id == event.conversationId ? Self.copyConversation(item, unreadCount: 0) : item
            }
        default:
            break
        }
    }

    public func closeActiveConversation() {
        activeConversation = nil
        messages = []
        hasMoreOlderMessages = false
    }

    public func clear() {
        conversations = []
        inboxPage = 1
        hasMoreConversations = false
        activeConversation = nil
        messages = []
        hasMoreOlderMessages = false
        draftsByConversation = [:]
        errorMessage = nil
    }

    private nonisolated static func parseTimestamp(_ raw: String?) -> Date {
        raw.flatMap(KelolaKelasFormatters.parseRFC3339) ?? .distantPast
    }

    public nonisolated static func sortChronological(_ list: [ChatMessageDTO]) -> [ChatMessageDTO] {
        list.sorted { parseTimestamp($0.createdAt) < parseTimestamp($1.createdAt) }
    }

    private nonisolated static func mergeUniqueChronological(existing: [ChatMessageDTO], incoming: [ChatMessageDTO]) -> [ChatMessageDTO] {
        var byId: [String: ChatMessageDTO] = [:]
        for msg in existing { byId[msg.id] = msg }
        for msg in incoming { byId[msg.id] = msg }
        return sortChronological(Array(byId.values))
    }

    private nonisolated static func copyConversation(
        _ item: ConversationDTO,
        lastMessage: ChatMessageDTO? = nil,
        lastMessageAt: String? = nil,
        unreadCount: Int? = nil
    ) -> ConversationDTO {
        ConversationDTO(
            id: item.id,
            tenantId: item.tenantId,
            kind: item.kind,
            subjectId: item.subjectId,
            parentUserId: item.parentUserId,
            memberUserId: item.memberUserId,
            createdByUserId: item.createdByUserId,
            createdAt: item.createdAt,
            lastMessageAt: lastMessageAt ?? item.lastMessageAt,
            lastMessage: lastMessage ?? item.lastMessage,
            unreadCount: unreadCount ?? item.unreadCount
        )
    }

    public nonisolated static func routeFromPushPayload(_ data: [String: String]) -> PushDeepLinkTarget? {
        guard let kind = (data["kind"] ?? data["type"])?.lowercased() else { return nil }
        let tenantId = data["tenant_id"].flatMap { $0.isEmpty ? nil : $0 }
        switch kind {
        case "chat_message", "system_notification", "payment_link":
            guard let convId = data["conversation_id"], !convId.isEmpty else { return nil }
            return .chatConversation(conversationId: convId, tenantId: tenantId)
        case "schedule_request":
            return .scheduleRequestDetail(requestId: data["request_id"] ?? data["schedule_request_id"], tenantId: tenantId)
        default:
            if kind.hasPrefix("billing_") {
                if let txId = data["transaction_id"], !txId.isEmpty {
                    return .transactionDetail(transactionId: txId)
                }
                return .enrollmentDetail(enrollmentId: data["enrollment_id"])
            }
            return nil
        }
    }
}
