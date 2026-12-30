import Foundation

public struct SessionAttendeeDTO: Codable, Sendable, Equatable, Identifiable {
    public let enrollmentId: String
    public let studentId: String
    public let firstName: String
    public let lastName: String
    public let attendanceStatus: String?

    public var id: String { enrollmentId }

    enum CodingKeys: String, CodingKey {
        case enrollmentId = "enrollment_id"
        case studentId = "student_id"
        case firstName = "first_name"
        case lastName = "last_name"
        case attendanceStatus = "attendance_status"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enrollmentId = try c.decode(String.self, forKey: .enrollmentId)
        self.studentId = try c.decodeIfPresent(String.self, forKey: .studentId) ?? ""
        self.firstName = try c.decodeIfPresent(String.self, forKey: .firstName) ?? ""
        self.lastName = try c.decodeIfPresent(String.self, forKey: .lastName) ?? ""
        self.attendanceStatus = try c.decodeIfPresent(String.self, forKey: .attendanceStatus)
    }

    public init(
        enrollmentId: String,
        studentId: String = "",
        firstName: String = "",
        lastName: String = "",
        attendanceStatus: String? = nil
    ) {
        self.enrollmentId = enrollmentId
        self.studentId = studentId
        self.firstName = firstName
        self.lastName = lastName
        self.attendanceStatus = attendanceStatus
    }

    public var fullName: String {
        let joined = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? enrollmentId : joined
    }
}

public struct BulkAttendanceItem: Codable, Sendable, Equatable {
    public let enrollmentId: String
    public let status: String

    enum CodingKeys: String, CodingKey {
        case enrollmentId = "enrollment_id"
        case status
    }

    public init(enrollmentId: String, status: String) {
        self.enrollmentId = enrollmentId
        self.status = status
    }
}

public struct BulkAttendanceRequest: Codable, Sendable, Equatable {
    public let sessionId: String
    public let items: [BulkAttendanceItem]

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case items
    }

    public init(sessionId: String, items: [BulkAttendanceItem]) {
        self.sessionId = sessionId
        self.items = items
    }
}

public struct BulkAttendanceResponse: Codable, Sendable, Equatable {
    public let sessionId: String
    public let attendances: [AttendanceDTO]

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case attendances
    }
}

public struct RescheduleSessionRequest: Codable, Sendable {
    public let newDate: String
    public let newStartTime: String
    public let newEndTime: String
    public let newTutorId: String?
    public let reason: String?

    enum CodingKeys: String, CodingKey {
        case newDate = "new_date"
        case newStartTime = "new_start_time"
        case newEndTime = "new_end_time"
        case newTutorId = "new_tutor_id"
        case reason
    }

    public init(newDate: String, newStartTime: String, newEndTime: String, newTutorId: String? = nil, reason: String? = nil) {
        self.newDate = newDate
        self.newStartTime = newStartTime
        self.newEndTime = newEndTime
        self.newTutorId = newTutorId
        self.reason = reason
    }
}

public struct SubstituteTutorRequest: Codable, Sendable {
    public let tutorId: String

    enum CodingKeys: String, CodingKey {
        case tutorId = "tutor_id"
    }

    public init(tutorId: String) {
        self.tutorId = tutorId
    }
}

public struct TutorOptionDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let firstName: String
    public let lastName: String
    public let email: String

    enum CodingKeys: String, CodingKey {
        case id
        case firstName = "first_name"
        case lastName = "last_name"
        case email
    }

    public var fullName: String {
        let joined = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? email : joined
    }
}

public struct CreateReportRequest: Codable, Sendable {
    public let enrollmentId: String
    public let title: String
    public let evaluationNotes: String?
    public let score: Double?

    enum CodingKeys: String, CodingKey {
        case enrollmentId = "enrollment_id"
        case title
        case evaluationNotes = "evaluation_notes"
        case score
    }

    public init(enrollmentId: String, title: String, evaluationNotes: String? = nil, score: Double? = nil) {
        self.enrollmentId = enrollmentId
        self.title = title
        self.evaluationNotes = evaluationNotes
        self.score = score
    }
}

public struct UpdateReportRequest: Codable, Sendable {
    public let title: String?
    public let evaluationNotes: String?
    public let score: Double?

    enum CodingKeys: String, CodingKey {
        case title
        case evaluationNotes = "evaluation_notes"
        case score
    }

    public init(title: String? = nil, evaluationNotes: String? = nil, score: Double? = nil) {
        self.title = title
        self.evaluationNotes = evaluationNotes
        self.score = score
    }
}

public struct ScheduleSlotDTO: Codable, Sendable, Equatable {
    public let dayOfWeek: Int
    public let startTime: String
    public let endTime: String

    enum CodingKeys: String, CodingKey {
        case dayOfWeek = "day_of_week"
        case startTime = "start_time"
        case endTime = "end_time"
    }

    public init(dayOfWeek: Int, startTime: String, endTime: String) {
        self.dayOfWeek = dayOfWeek
        self.startTime = startTime
        self.endTime = endTime
    }
}

public struct ScheduleRequestDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tenantId: String
    public let classId: String
    public let studentId: String
    public let parentId: String
    public let status: String
    public let billingCycle: String
    public let paymentMethod: String
    public let privateSlotLimit: Int?
    public let slots: [ScheduleSlotDTO]
    public let approvedSlots: [ScheduleSlotDTO]?
    public let recommendedSlots: [ScheduleSlotDTO]?
    public let note: String?
    public let rejectionReason: String?
    public let createdAt: String?
    public let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case classId = "class_id"
        case studentId = "student_id"
        case parentId = "parent_id"
        case status
        case billingCycle = "billing_cycle"
        case paymentMethod = "payment_method"
        case privateSlotLimit = "private_slot_limit"
        case slots
        case approvedSlots = "approved_slots"
        case recommendedSlots = "recommended_slots"
        case note
        case rejectionReason = "rejection_reason"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.tenantId = try c.decodeIfPresent(String.self, forKey: .tenantId) ?? ""
        self.classId = try c.decodeIfPresent(String.self, forKey: .classId) ?? ""
        self.studentId = try c.decodeIfPresent(String.self, forKey: .studentId) ?? ""
        self.parentId = try c.decodeIfPresent(String.self, forKey: .parentId) ?? ""
        self.status = try c.decodeIfPresent(String.self, forKey: .status) ?? "pending"
        self.billingCycle = try c.decodeIfPresent(String.self, forKey: .billingCycle) ?? "monthly"
        self.paymentMethod = try c.decodeIfPresent(String.self, forKey: .paymentMethod) ?? "VC"
        self.privateSlotLimit = try c.decodeIfPresent(Int.self, forKey: .privateSlotLimit)
        self.slots = try c.decodeIfPresent([ScheduleSlotDTO].self, forKey: .slots) ?? []
        self.approvedSlots = try c.decodeIfPresent([ScheduleSlotDTO].self, forKey: .approvedSlots)
        self.recommendedSlots = try c.decodeIfPresent([ScheduleSlotDTO].self, forKey: .recommendedSlots)
        self.note = try c.decodeIfPresent(String.self, forKey: .note)
        self.rejectionReason = try c.decodeIfPresent(String.self, forKey: .rejectionReason)
        self.createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        self.updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
    }

    public init(
        id: String,
        tenantId: String = "",
        classId: String = "",
        studentId: String = "",
        parentId: String = "",
        status: String = "pending",
        billingCycle: String = "monthly",
        paymentMethod: String = "VC",
        privateSlotLimit: Int? = nil,
        slots: [ScheduleSlotDTO] = [],
        approvedSlots: [ScheduleSlotDTO]? = nil,
        recommendedSlots: [ScheduleSlotDTO]? = nil,
        note: String? = nil,
        rejectionReason: String? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.tenantId = tenantId
        self.classId = classId
        self.studentId = studentId
        self.parentId = parentId
        self.status = status
        self.billingCycle = billingCycle
        self.paymentMethod = paymentMethod
        self.privateSlotLimit = privateSlotLimit
        self.slots = slots
        self.approvedSlots = approvedSlots
        self.recommendedSlots = recommendedSlots
        self.note = note
        self.rejectionReason = rejectionReason
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct ApproveScheduleRequestPayload: Codable, Sendable {
    public let selectedSlotIndexes: [Int]
    public let proposalSnapshot: [ScheduleSlotDTO]
    public let expectedPrivateSlotLimit: Int?

    enum CodingKeys: String, CodingKey {
        case selectedSlotIndexes = "selected_slot_indexes"
        case proposalSnapshot = "proposal_snapshot"
        case expectedPrivateSlotLimit = "expected_private_slot_limit"
    }
}

public struct RejectScheduleRequestPayload: Codable, Sendable {
    public let reason: String?
    public let recommendedSlots: [ScheduleSlotDTO]?

    enum CodingKeys: String, CodingKey {
        case reason
        case recommendedSlots = "recommended_slots"
    }
}
