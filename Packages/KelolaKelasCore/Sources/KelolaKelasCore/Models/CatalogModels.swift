import Foundation

/// Decodes flexible backend text fields that may be a JSON string, `{"text": "..."}`, or another object/null.
public enum FlexibleTextValue: Codable, Sendable, Equatable {
    case text(String)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .text("")
            return
        }
        if let str = try? container.decode(String.self) {
            self = .text(str)
            return
        }
        if let dict = try? container.decode([String: String].self), let nested = dict["text"] {
            self = .text(nested)
            return
        }
        self = .text("")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .text(let str):
            try container.encode(str)
        }
    }

    public var stringValue: String {
        switch self {
        case .text(let str): return str
        }
    }

    public static func optional(from raw: String) -> FlexibleTextValue? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : .text(trimmed)
    }
}

public struct CatalogScheduleDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let dayOfWeek: Int
    public let startTime: String
    public let endTime: String
    public let location: String?
    public let capacity: Int
    public let availableSlots: Int64
    public let isAvailable: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case dayOfWeek = "day_of_week"
        case startTime = "start_time"
        case endTime = "end_time"
        case location
        case capacity
        case availableSlots = "available_slots"
        case isAvailable = "is_available"
    }
}

public struct CatalogItemDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tenantId: String
    public let tenantName: String
    public let tenantAddress: String?
    public let categoryId: String
    public let categoryName: String
    public let name: String
    public let description: FlexibleTextValue?
    public let type: String
    public let price: Int64
    public let privateSlotLimit: Int?
    public let isEnrollable: Bool
    public let createdAt: String?
    public let ratingAverage: Double?
    public let ratingCount: Int64
    public let distanceKm: Double?
    public let schedules: [CatalogScheduleDTO]

    public var descriptionText: String { description?.stringValue ?? "" }
    public var isPrivate: Bool { type.lowercased() == "private" }

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case tenantName = "tenant_name"
        case tenantAddress = "tenant_address"
        case categoryId = "category_id"
        case categoryName = "category_name"
        case name
        case description
        case type
        case price
        case privateSlotLimit = "private_slot_limit"
        case isEnrollable = "is_enrollable"
        case createdAt = "created_at"
        case ratingAverage = "rating_average"
        case ratingCount = "rating_count"
        case distanceKm = "distance_km"
        case schedules
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.tenantId = try c.decodeIfPresent(String.self, forKey: .tenantId) ?? ""
        self.tenantName = try c.decodeIfPresent(String.self, forKey: .tenantName) ?? ""
        self.tenantAddress = try c.decodeIfPresent(String.self, forKey: .tenantAddress)
        self.categoryId = try c.decodeIfPresent(String.self, forKey: .categoryId) ?? ""
        self.categoryName = try c.decodeIfPresent(String.self, forKey: .categoryName) ?? ""
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.description = try c.decodeIfPresent(FlexibleTextValue.self, forKey: .description)
        self.type = try c.decodeIfPresent(String.self, forKey: .type) ?? "group"
        self.price = try c.decodeIfPresent(Int64.self, forKey: .price) ?? 0
        self.privateSlotLimit = try c.decodeIfPresent(Int.self, forKey: .privateSlotLimit)
        self.isEnrollable = try c.decodeIfPresent(Bool.self, forKey: .isEnrollable) ?? false
        self.createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        self.ratingAverage = try c.decodeIfPresent(Double.self, forKey: .ratingAverage)
        self.ratingCount = try c.decodeIfPresent(Int64.self, forKey: .ratingCount) ?? 0
        self.distanceKm = try c.decodeIfPresent(Double.self, forKey: .distanceKm)
        self.schedules = try c.decodeIfPresent([CatalogScheduleDTO].self, forKey: .schedules) ?? []
    }
}

public struct CatalogListDataDTO: Codable, Sendable, Equatable {
    public let catalogOpen: Bool
    public let items: [CatalogItemDTO]
    public let pagination: PaginationMeta

    enum CodingKeys: String, CodingKey {
        case catalogOpen = "catalog_open"
        case items
        case pagination
    }
}

public struct ClassReviewDTO: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(rating)-\(createdAt ?? "")-\(comment.prefix(12))" }
    public let rating: Int
    public let comment: String
    public let createdAt: String?
    public let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case rating
        case comment
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

public struct PublicTenantDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let address: String?
    public let latitude: Double?
    public let longitude: Double?
}

public struct VoucherPreviewRequest: Codable, Sendable {
    public let voucherCode: String
    enum CodingKeys: String, CodingKey { case voucherCode = "voucher_code" }
    public init(voucherCode: String) { self.voucherCode = voucherCode }
}

public struct VoucherPreviewResponse: Codable, Sendable, Equatable {
    public let discountAmount: Int64
    public let grossAmount: Int64
    enum CodingKeys: String, CodingKey {
        case discountAmount = "discount_amount"
        case grossAmount = "gross_amount"
    }
}

public struct EnrollmentCheckoutRequest: Codable, Sendable {
    public let studentId: String
    public let billingCycle: String
    public let scheduleId: String?
    public let paymentMethod: String?
    public let voucherCode: String?

    enum CodingKeys: String, CodingKey {
        case studentId = "student_id"
        case billingCycle = "billing_cycle"
        case scheduleId = "schedule_id"
        case paymentMethod = "payment_method"
        case voucherCode = "voucher_code"
    }

    public init(
        studentId: String,
        billingCycle: String,
        scheduleId: String? = nil,
        paymentMethod: String? = nil,
        voucherCode: String? = nil
    ) {
        self.studentId = studentId
        self.billingCycle = billingCycle
        self.scheduleId = scheduleId
        self.paymentMethod = paymentMethod
        self.voucherCode = voucherCode
    }
}

public struct EnrollmentPaymentDTO: Codable, Sendable, Equatable {
    public let transactionId: String
    public let checkoutSessionUrl: String?
    public let grossAmount: Int64
    public let status: String
    public let paymentMethod: String?
    public let vaNumber: String?
    public let qrString: String?
    public let appUrl: String?
    public let expiresAt: String?

    enum CodingKeys: String, CodingKey {
        case transactionId = "transaction_id"
        case checkoutSessionUrl = "checkout_session_url"
        case grossAmount = "gross_amount"
        case status
        case paymentMethod = "payment_method"
        case vaNumber = "va_number"
        case qrString = "qr_string"
        case appUrl = "app_url"
        case expiresAt = "expires_at"
    }
}

public struct EnrollmentCheckoutResponse: Codable, Sendable, Equatable {
    public let enrollment: EnrollmentDTO
    public let payment: EnrollmentPaymentDTO
}

public struct CreateScheduleRequestPayload: Codable, Sendable {
    public let studentId: String
    public let billingCycle: String
    public let paymentMethod: String?
    public let slots: [ScheduleSlotDTO]
    public let note: String?

    enum CodingKeys: String, CodingKey {
        case studentId = "student_id"
        case billingCycle = "billing_cycle"
        case paymentMethod = "payment_method"
        case slots
        case note
    }

    public init(studentId: String, billingCycle: String, paymentMethod: String? = nil, slots: [ScheduleSlotDTO], note: String? = nil) {
        self.studentId = studentId
        self.billingCycle = billingCycle
        self.paymentMethod = paymentMethod
        self.slots = slots
        self.note = note
    }
}

public struct SubmitReviewRequest: Codable, Sendable {
    public let rating: Int
    public let comment: String
    public init(rating: Int, comment: String) {
        self.rating = rating
        self.comment = comment
    }
}
