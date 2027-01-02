import Foundation

public struct ChatMessageDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let conversationId: String
    public let senderUserId: String?
    public let senderKind: String
    public let body: String
    public let clientMessageId: String?
    public let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case conversationId = "conversation_id"
        case senderUserId = "sender_user_id"
        case senderKind = "sender_kind"
        case body
        case clientMessageId = "client_message_id"
        case createdAt = "created_at"
    }

    public init(
        id: String,
        conversationId: String,
        senderUserId: String? = nil,
        senderKind: String,
        body: String,
        clientMessageId: String? = nil,
        createdAt: String
    ) {
        self.id = id
        self.conversationId = conversationId
        self.senderUserId = senderUserId
        self.senderKind = senderKind
        self.body = body
        self.clientMessageId = clientMessageId
        self.createdAt = createdAt
    }
}

public struct ConversationDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tenantId: String
    public let kind: String
    public let subjectId: String?
    public let parentUserId: String?
    public let memberUserId: String?
    public let createdByUserId: String?
    public let createdAt: String?
    public let lastMessageAt: String?
    public let lastMessage: ChatMessageDTO?
    public let unreadCount: Int

    public var isReadOnlyNotification: Bool {
        kind == "notification"
    }

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case kind
        case subjectId = "subject_id"
        case parentUserId = "parent_user_id"
        case memberUserId = "member_user_id"
        case createdByUserId = "created_by_user_id"
        case createdAt = "created_at"
        case lastMessageAt = "last_message_at"
        case lastMessage = "last_message"
        case unreadCount = "unread_count"
    }

    public init(
        id: String,
        tenantId: String,
        kind: String,
        subjectId: String? = nil,
        parentUserId: String? = nil,
        memberUserId: String? = nil,
        createdByUserId: String? = nil,
        createdAt: String? = nil,
        lastMessageAt: String? = nil,
        lastMessage: ChatMessageDTO? = nil,
        unreadCount: Int = 0
    ) {
        self.id = id
        self.tenantId = tenantId
        self.kind = kind
        self.subjectId = subjectId
        self.parentUserId = parentUserId
        self.memberUserId = memberUserId
        self.createdByUserId = createdByUserId
        self.createdAt = createdAt
        self.lastMessageAt = lastMessageAt
        self.lastMessage = lastMessage
        self.unreadCount = unreadCount
    }
}

public struct SendMessageRequest: Codable, Sendable {
    public let body: String
    public let clientMessageId: String

    enum CodingKeys: String, CodingKey {
        case body
        case clientMessageId = "client_message_id"
    }

    public init(body: String, clientMessageId: String) {
        self.body = body
        self.clientMessageId = clientMessageId
    }
}

public struct CreateConversationRequest: Codable, Sendable {
    public let kind: String
    public let subjectId: String?

    enum CodingKeys: String, CodingKey {
        case kind
        case subjectId = "subject_id"
    }

    public init(kind: String, subjectId: String? = nil) {
        self.kind = kind
        self.subjectId = subjectId
    }
}

public struct WsTicketResponse: Codable, Sendable, Equatable {
    public let ticket: String
    public let expiresAt: String

    enum CodingKeys: String, CodingKey {
        case ticket
        case expiresAt = "expires_at"
    }
}

public struct WsEventDTO: Codable, Sendable, Equatable {
    public let type: String
    public let conversationId: String
    public let message: ChatMessageDTO?
    public let userId: String?
    public let readAt: String?

    enum CodingKeys: String, CodingKey {
        case type
        case conversationId = "conversation_id"
        case message
        case userId = "user_id"
        case readAt = "read_at"
    }
}
