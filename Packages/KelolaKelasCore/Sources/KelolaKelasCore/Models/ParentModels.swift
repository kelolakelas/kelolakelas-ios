import Foundation

public struct PaginationMeta: Codable, Sendable, Equatable {
    public let page: Int
    public let pageSize: Int
    public let totalItems: Int
    public let totalPages: Int

    enum CodingKeys: String, CodingKey {
        case page
        case pageSize = "page_size"
        case totalItems = "total_items"
        case totalPages = "total_pages"
    }

    public init(page: Int = 1, pageSize: Int = 20, totalItems: Int = 0, totalPages: Int = 0) {
        self.page = page
        self.pageSize = pageSize
        self.totalItems = totalItems
        self.totalPages = totalPages
    }
}

public struct PaginatedResponse<T: Codable & Sendable>: Codable, Sendable {
    public let items: [T]
    public let pagination: PaginationMeta

    public init(items: [T] = [], pagination: PaginationMeta = PaginationMeta()) {
        self.items = items
        self.pagination = pagination
    }
}

public struct StudentDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let parentId: String
    public let firstName: String
    public let lastName: String
    public let nickname: String?
    public let gender: String?
    public let dateOfBirth: String?
    public let createdAt: String?
    public let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case parentId = "parent_id"
        case firstName = "first_name"
        case lastName = "last_name"
        case nickname
        case gender
        case dateOfBirth = "date_of_birth"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(
        id: String,
        parentId: String = "",
        firstName: String = "",
        lastName: String = "",
        nickname: String? = nil,
        gender: String? = nil,
        dateOfBirth: String? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.parentId = parentId
        self.firstName = firstName
        self.lastName = lastName
        self.nickname = nickname
        self.gender = gender
        self.dateOfBirth = dateOfBirth
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var fullName: String {
        let joined = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? (nickname ?? id) : joined
    }
}

public struct StudentUpsertRequest: Codable, Sendable {
    public let firstName: String
    public let lastName: String
    public let nickname: String?
    public let gender: String?
    public let dateOfBirth: String?

    enum CodingKeys: String, CodingKey {
        case firstName = "first_name"
        case lastName = "last_name"
        case nickname
        case gender
        case dateOfBirth = "date_of_birth"
    }

    public init(
        firstName: String,
        lastName: String,
        nickname: String? = nil,
        gender: String? = nil,
        dateOfBirth: String? = nil
    ) {
        self.firstName = firstName
        self.lastName = lastName
        self.nickname = nickname?.isEmpty == true ? nil : nickname
        self.gender = gender?.isEmpty == true ? nil : gender
        self.dateOfBirth = dateOfBirth?.isEmpty == true ? nil : dateOfBirth
    }
}

public struct ClassSummaryDTO: Codable, Sendable, Equatable {
    public let id: String
    public let tenantId: String
    public let name: String
    public let type: String
    public let price: Int64

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case name
        case type
        case price
    }

    public init(id: String, tenantId: String = "", name: String = "", type: String = "", price: Int64 = 0) {
        self.id = id
        self.tenantId = tenantId
        self.name = name
        self.type = type
        self.price = price
    }
}

public struct ScheduleSummaryDTO: Codable, Sendable, Equatable {
    public let id: String?
    public let dayOfWeek: Int
    public let startTime: String
    public let endTime: String
    public let location: String?
    public let validFrom: String?
    public let validUntil: String?

    enum CodingKeys: String, CodingKey {
        case id
        case dayOfWeek = "day_of_week"
        case startTime = "start_time"
        case endTime = "end_time"
        case location
        case validFrom = "valid_from"
        case validUntil = "valid_until"
    }
}

public struct EnrollmentRefDTO: Codable, Sendable, Equatable {
    public let id: String
    public let tenantId: String
    public let studentId: String
    public let classId: String
    public let status: String
    public let student: StudentDTO?
    public let classInfo: ClassSummaryDTO?

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case studentId = "student_id"
        case classId = "class_id"
        case status
        case student
        case classInfo = "class"
    }
}

public struct SessionDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let classId: String
    public let tutorId: String?
    public let sessionDate: String
    public let startTime: String
    public let endTime: String
    public let status: String
    public let scheduleId: String?
    public let enrollmentId: String?
    public let rescheduledFromSessionId: String?
    public let classInfo: ClassSummaryDTO?
    public let schedule: ScheduleSummaryDTO?
    public let enrollment: EnrollmentRefDTO?

    enum CodingKeys: String, CodingKey {
        case id
        case classId = "class_id"
        case tutorId = "tutor_id"
        case sessionDate = "session_date"
        case startTime = "start_time"
        case endTime = "end_time"
        case status
        case scheduleId = "schedule_id"
        case enrollmentId = "enrollment_id"
        case rescheduledFromSessionId = "rescheduled_from_session_id"
        case classInfo = "class"
        case schedule
        case enrollment
    }

    public init(
        id: String,
        classId: String = "",
        tutorId: String? = nil,
        sessionDate: String = "",
        startTime: String = "",
        endTime: String = "",
        status: String = "scheduled",
        scheduleId: String? = nil,
        enrollmentId: String? = nil,
        rescheduledFromSessionId: String? = nil,
        classInfo: ClassSummaryDTO? = nil,
        schedule: ScheduleSummaryDTO? = nil,
        enrollment: EnrollmentRefDTO? = nil
    ) {
        self.id = id
        self.classId = classId
        self.tutorId = tutorId
        self.sessionDate = sessionDate
        self.startTime = startTime
        self.endTime = endTime
        self.status = status
        self.scheduleId = scheduleId
        self.enrollmentId = enrollmentId
        self.rescheduledFromSessionId = rescheduledFromSessionId
        self.classInfo = classInfo
        self.schedule = schedule
        self.enrollment = enrollment
    }
}

public struct AttendanceDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let enrollmentId: String
    public let sessionId: String
    public let date: String
    public let status: String
    public let createdAt: String?
    public let updatedAt: String?
    public let session: SessionDTO?

    enum CodingKeys: String, CodingKey {
        case id
        case enrollmentId = "enrollment_id"
        case sessionId = "session_id"
        case date
        case status
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case session
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.enrollmentId = try c.decode(String.self, forKey: .enrollmentId)
        self.sessionId = try c.decode(String.self, forKey: .sessionId)
        self.date = try c.decodeIfPresent(String.self, forKey: .date) ?? ""
        self.status = try c.decodeIfPresent(String.self, forKey: .status) ?? ""
        self.createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        self.updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
        self.session = try c.decodeIfPresent(SessionDTO.self, forKey: .session)
    }

    public init(
        id: String,
        enrollmentId: String,
        sessionId: String,
        date: String = "",
        status: String = "",
        createdAt: String? = nil,
        updatedAt: String? = nil,
        session: SessionDTO? = nil
    ) {
        self.id = id
        self.enrollmentId = enrollmentId
        self.sessionId = sessionId
        self.date = date
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.session = session
    }
}

public struct ReportDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tenantId: String
    public let enrollmentId: String
    public let reporterId: String
    public let title: String
    public let evaluationNotes: String?
    public let score: Double?
    public let createdAt: String?
    public let updatedAt: String?
    public let enrollment: EnrollmentRefDTO?

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case enrollmentId = "enrollment_id"
        case reporterId = "reporter_id"
        case title
        case evaluationNotes = "evaluation_notes"
        case score
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case enrollment
    }
}

public struct PrivateScheduleDTO: Codable, Sendable, Equatable, Identifiable {
    public let scheduleId: String?
    public let dayOfWeek: Int
    public let startTime: String
    public let endTime: String
    public let location: String?
    public let validFrom: String?
    public let validUntil: String?

    public var id: String { scheduleId ?? "\(dayOfWeek)-\(startTime)-\(endTime)" }
    public var stableId: String { id }

    enum CodingKeys: String, CodingKey {
        case scheduleId = "id"
        case dayOfWeek = "day_of_week"
        case startTime = "start_time"
        case endTime = "end_time"
        case location
        case validFrom = "valid_from"
        case validUntil = "valid_until"
    }
}

public struct EnrollmentDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tenantId: String
    public let studentId: String
    public let classId: String
    public let status: String
    public let billingCycle: String
    public let scheduleId: String?
    public let schedule: ScheduleSummaryDTO?
    public let privateSchedules: [PrivateScheduleDTO]?
    public let joinedAt: String?
    public let updatedAt: String?
    public let classInfo: ClassSummaryDTO?
    public let student: StudentDTO?

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case studentId = "student_id"
        case classId = "class_id"
        case status
        case billingCycle = "billing_cycle"
        case scheduleId = "schedule_id"
        case schedule
        case privateSchedules = "private_schedules"
        case joinedAt = "joined_at"
        case updatedAt = "updated_at"
        case classInfo = "class"
        case student
    }

    public init(
        id: String,
        tenantId: String = "",
        studentId: String = "",
        classId: String = "",
        status: String = "",
        billingCycle: String = "monthly",
        scheduleId: String? = nil,
        schedule: ScheduleSummaryDTO? = nil,
        privateSchedules: [PrivateScheduleDTO]? = nil,
        joinedAt: String? = nil,
        updatedAt: String? = nil,
        classInfo: ClassSummaryDTO? = nil,
        student: StudentDTO? = nil
    ) {
        self.id = id
        self.tenantId = tenantId
        self.studentId = studentId
        self.classId = classId
        self.status = status
        self.billingCycle = billingCycle
        self.scheduleId = scheduleId
        self.schedule = schedule
        self.privateSchedules = privateSchedules
        self.joinedAt = joinedAt
        self.updatedAt = updatedAt
        self.classInfo = classInfo
        self.student = student
    }
}

public struct BillingTransactionDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let merchantOrderId: String?
    public let tenantId: String
    public let parentId: String
    public let studentId: String
    public let enrollmentId: String
    public let subtotalAmount: Int64
    public let discountAmount: Int64
    public let grossAmount: Int64
    public let platformFee: Int64
    public let paymentGatewayFee: Int64
    public let netAmount: Int64
    public let currency: String
    public let status: String
    public let paymentMethod: String?
    public let vaNumber: String?
    public let qrString: String?
    public let appUrl: String?
    public let checkoutSessionUrl: String?
    public let invoiceExpiresAt: String?
    public let expiredAt: String?
    public let paidAt: String?
    public let createdAt: String?
    public let updatedAt: String?
    public let reconciliationStatus: String?

    enum CodingKeys: String, CodingKey {
        case id
        case merchantOrderId = "merchant_order_id"
        case tenantId = "tenant_id"
        case parentId = "parent_id"
        case studentId = "student_id"
        case enrollmentId = "enrollment_id"
        case subtotalAmount = "subtotal_amount"
        case discountAmount = "discount_amount"
        case grossAmount = "gross_amount"
        case platformFee = "platform_fee"
        case paymentGatewayFee = "payment_gateway_fee"
        case netAmount = "net_amount"
        case currency
        case status
        case paymentMethod = "payment_method"
        case vaNumber = "va_number"
        case qrString = "qr_string"
        case appUrl = "app_url"
        case checkoutSessionUrl = "checkout_session_url"
        case invoiceExpiresAt = "invoice_expires_at"
        case expiredAt = "expired_at"
        case paidAt = "paid_at"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case reconciliationStatus = "reconciliation_status"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.merchantOrderId = try c.decodeIfPresent(String.self, forKey: .merchantOrderId)
        self.tenantId = try c.decodeIfPresent(String.self, forKey: .tenantId) ?? ""
        self.parentId = try c.decodeIfPresent(String.self, forKey: .parentId) ?? ""
        self.studentId = try c.decodeIfPresent(String.self, forKey: .studentId) ?? ""
        self.enrollmentId = try c.decodeIfPresent(String.self, forKey: .enrollmentId) ?? ""
        self.subtotalAmount = try c.decodeIfPresent(Int64.self, forKey: .subtotalAmount) ?? 0
        self.discountAmount = try c.decodeIfPresent(Int64.self, forKey: .discountAmount) ?? 0
        self.grossAmount = try c.decodeIfPresent(Int64.self, forKey: .grossAmount) ?? 0
        self.platformFee = try c.decodeIfPresent(Int64.self, forKey: .platformFee) ?? 0
        self.paymentGatewayFee = try c.decodeIfPresent(Int64.self, forKey: .paymentGatewayFee) ?? 0
        self.netAmount = try c.decodeIfPresent(Int64.self, forKey: .netAmount) ?? 0
        self.currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "IDR"
        self.status = try c.decodeIfPresent(String.self, forKey: .status) ?? ""
        self.paymentMethod = try c.decodeIfPresent(String.self, forKey: .paymentMethod)
        self.vaNumber = try c.decodeIfPresent(String.self, forKey: .vaNumber)
        self.qrString = try c.decodeIfPresent(String.self, forKey: .qrString)
        self.appUrl = try c.decodeIfPresent(String.self, forKey: .appUrl)
        self.checkoutSessionUrl = try c.decodeIfPresent(String.self, forKey: .checkoutSessionUrl)
        self.invoiceExpiresAt = try c.decodeIfPresent(String.self, forKey: .invoiceExpiresAt)
        self.expiredAt = try c.decodeIfPresent(String.self, forKey: .expiredAt)
        self.paidAt = try c.decodeIfPresent(String.self, forKey: .paidAt)
        self.createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        self.updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
        self.reconciliationStatus = try c.decodeIfPresent(String.self, forKey: .reconciliationStatus)
    }

    public init(
        id: String,
        merchantOrderId: String? = nil,
        tenantId: String = "",
        parentId: String = "",
        studentId: String = "",
        enrollmentId: String = "",
        subtotalAmount: Int64 = 0,
        discountAmount: Int64 = 0,
        grossAmount: Int64 = 0,
        platformFee: Int64 = 0,
        paymentGatewayFee: Int64 = 0,
        netAmount: Int64 = 0,
        currency: String = "IDR",
        status: String = "",
        paymentMethod: String? = nil,
        vaNumber: String? = nil,
        qrString: String? = nil,
        appUrl: String? = nil,
        checkoutSessionUrl: String? = nil,
        invoiceExpiresAt: String? = nil,
        expiredAt: String? = nil,
        paidAt: String? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil,
        reconciliationStatus: String? = nil
    ) {
        self.id = id
        self.merchantOrderId = merchantOrderId
        self.tenantId = tenantId
        self.parentId = parentId
        self.studentId = studentId
        self.enrollmentId = enrollmentId
        self.subtotalAmount = subtotalAmount
        self.discountAmount = discountAmount
        self.grossAmount = grossAmount
        self.platformFee = platformFee
        self.paymentGatewayFee = paymentGatewayFee
        self.netAmount = netAmount
        self.currency = currency
        self.status = status
        self.paymentMethod = paymentMethod
        self.vaNumber = vaNumber
        self.qrString = qrString
        self.appUrl = appUrl
        self.checkoutSessionUrl = checkoutSessionUrl
        self.invoiceExpiresAt = invoiceExpiresAt
        self.expiredAt = expiredAt
        self.paidAt = paidAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.reconciliationStatus = reconciliationStatus
    }
}
