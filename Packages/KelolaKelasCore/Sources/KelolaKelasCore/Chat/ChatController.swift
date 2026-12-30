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
    @Published public private(set) var conversations: [ConversationDTO] = []
    @Published public private(set) var activeConversation: ConversationDTO?
    @Published public private(set) var messages: [ChatMessageDTO] = []
    @Published public private(set) var draftsByConversation: [String: PendingDraft] = [:]
    @Published public var errorMessage: String?

    private let api: APIClient
    private let idGenerator: () -> String

    public init(api: APIClient, idGenerator: @escaping () -> String = { UUID().uuidString }) {
        self.api = api
        self.idGenerator = idGenerator
    }

    public var totalUnreadCount: Int {
        conversations.reduce(0) { $0 + $1.unreadCount }
    }

    public var canComposeInActiveConversation: Bool {
        activeConversation?.isReadOnlyNotification == false
    }

    public func loadInbox(page: Int = 1) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            conversations = try await api.listConversations(page: page, pageSize: 50)
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func openConversation(_ conversationId: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let conv = try await api.getConversation(id: conversationId)
            let msgs = try await api.listMessages(conversationId: conversationId, limit: 50)
            activeConversation = conv
            messages = msgs
            try? await api.markConversationRead(conversationId: conversationId)
            conversations = conversations.map { item in
                item.id == conversationId
                    ? ConversationDTO(
                        id: item.id,
                        tenantId: item.tenantId,
                        kind: item.kind,
                        subjectId: item.subjectId,
                        parentUserId: item.parentUserId,
                        memberUserId: item.memberUserId,
                        createdByUserId: item.createdByUserId,
                        createdAt: item.createdAt,
                        lastMessageAt: item.lastMessageAt,
                        lastMessage: item.lastMessage,
                        unreadCount: 0
                    )
                    : item
            }
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func catchUpActiveConversation() async {
        let activeId = activeConversation?.id
        await loadInbox()
        if let activeId, let fresh = try? await api.listMessages(conversationId: activeId, limit: 50) {
            messages = fresh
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
            let saved = try await api.sendMessage(
                conversationId: conversationId,
                body: trimmed,
                clientMessageId: clientMessageId
            )
            var merged = [saved]
            var seen = Set<String>([saved.id])
            for existingMsg in messages where !seen.contains(existingMsg.id) {
                seen.insert(existingMsg.id)
                merged.append(existingMsg)
            }
            messages = merged
            draftsByConversation.removeValue(forKey: conversationId)
            return true
        } catch {
            // Preserve draft & clientMessageId for idempotent retry.
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func applyWsEvent(_ event: WsEventDTO) {
        switch event.type {
        case "message.created":
            guard let msg = event.message, activeConversation?.id == event.conversationId else { return }
            if !messages.contains(where: { $0.id == msg.id }) {
                messages.insert(msg, at: 0)
            }
        case "conversation.read":
            conversations = conversations.map { item in
                item.id == event.conversationId
                    ? ConversationDTO(
                        id: item.id,
                        tenantId: item.tenantId,
                        kind: item.kind,
                        subjectId: item.subjectId,
                        parentUserId: item.parentUserId,
                        memberUserId: item.memberUserId,
                        createdByUserId: item.createdByUserId,
                        createdAt: item.createdAt,
                        lastMessageAt: item.lastMessageAt,
                        lastMessage: item.lastMessage,
                        unreadCount: 0
                    )
                    : item
            }
        default:
            break
        }
    }

    public func closeActiveConversation() {
        activeConversation = nil
        messages = []
    }

    public func clear() {
        conversations = []
        activeConversation = nil
        messages = []
        draftsByConversation = [:]
        errorMessage = nil
    }

    public nonisolated static func routeFromPushPayload(_ data: [String: String]) -> PushDeepLinkTarget? {
        guard let kind = data["kind"]?.lowercased() else { return nil }
        let tenantId = data["tenant_id"].flatMap { $0.isEmpty ? nil : $0 }
        switch kind {
        case "chat_message", "system_notification", "payment_link":
            guard let convId = data["conversation_id"], !convId.isEmpty else { return nil }
            return .chatConversation(conversationId: convId, tenantId: tenantId)
        case "schedule_request":
            return .scheduleRequestDetail(requestId: data["request_id"], tenantId: tenantId)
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
