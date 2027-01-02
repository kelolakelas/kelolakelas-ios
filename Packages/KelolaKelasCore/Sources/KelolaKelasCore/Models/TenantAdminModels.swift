import Foundation

// MARK: - Overview & Sales Summary

public struct CurrencySalesTotalDTO: Codable, Sendable, Equatable {
    public let currency: String
    public let transactionCount: Int64
    public let grossAmount: Int64
    public let netAmount: Int64

    enum CodingKeys: String, CodingKey {
        case currency
        case transactionCount = "transaction_count"
        case grossAmount = "gross_amount"
        case netAmount = "net_amount"
    }
}

public struct SalesSummaryDTO: Codable, Sendable, Equatable {
    public let from: String
    public let to: String
    public let totals: [CurrencySalesTotalDTO]
}

// MARK: - Categories, Classes & Schedules

public struct CategoryDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tenantId: String
    public let name: String
    public let description: FlexibleTextValue?
    public let createdAt: String?

    public var descriptionText: String { description?.stringValue ?? "" }

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case name
        case description
        case createdAt = "created_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.tenantId = try c.decodeIfPresent(String.self, forKey: .tenantId) ?? ""
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.description = try c.decodeIfPresent(FlexibleTextValue.self, forKey: .description)
        self.createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

public struct CreateCategoryRequest: Codable, Sendable {
    public let name: String
    public let description: FlexibleTextValue?
    public init(name: String, description: FlexibleTextValue? = nil) {
        self.name = name
        self.description = description
    }
}

public struct UpdateCategoryRequest: Codable, Sendable {
    public let name: String?
    public let description: FlexibleTextValue?
    public init(name: String? = nil, description: FlexibleTextValue? = nil) {
        self.name = name
        self.description = description
    }
}

public struct ClassCategoryRefDTO: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
}

public struct ClassEntityDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tenantId: String
    public let categoryId: String
    public let name: String
    public let description: FlexibleTextValue?
    public let type: String
    public let price: Int64
    public let privateSlotLimit: Int?
    public let isPublished: Bool
    public let enrollmentStatus: String
    public let createdAt: String?
    public let category: ClassCategoryRefDTO?
    public let teacherIds: [String]

    public var descriptionText: String { description?.stringValue ?? "" }
    public var isPrivate: Bool { type.lowercased() == "private" }

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case categoryId = "category_id"
        case name
        case description
        case type
        case price
        case privateSlotLimit = "private_slot_limit"
        case isPublished = "is_published"
        case enrollmentStatus = "enrollment_status"
        case createdAt = "created_at"
        case category
        case teacherIds = "teacher_ids"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.tenantId = try c.decodeIfPresent(String.self, forKey: .tenantId) ?? ""
        self.categoryId = try c.decodeIfPresent(String.self, forKey: .categoryId) ?? ""
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.description = try c.decodeIfPresent(FlexibleTextValue.self, forKey: .description)
        self.type = try c.decodeIfPresent(String.self, forKey: .type) ?? "group"
        self.price = try c.decodeIfPresent(Int64.self, forKey: .price) ?? 0
        self.privateSlotLimit = try c.decodeIfPresent(Int.self, forKey: .privateSlotLimit)
        self.isPublished = try c.decodeIfPresent(Bool.self, forKey: .isPublished) ?? false
        self.enrollmentStatus = try c.decodeIfPresent(String.self, forKey: .enrollmentStatus) ?? "open"
        self.createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        self.category = try c.decodeIfPresent(ClassCategoryRefDTO.self, forKey: .category)
        self.teacherIds = try c.decodeIfPresent([String].self, forKey: .teacherIds) ?? []
    }
}

public struct NewClassPayload: Codable, Sendable {
    public let name: String
    public let type: String
    public let price: Int64
    public let description: FlexibleTextValue?
    public let privateSlotLimit: Int?
    public let isPublished: Bool?
    public let enrollmentStatus: String?

    enum CodingKeys: String, CodingKey {
        case name, type, price, description
        case privateSlotLimit = "private_slot_limit"
        case isPublished = "is_published"
        case enrollmentStatus = "enrollment_status"
    }

    public init(
        name: String,
        type: String,
        price: Int64,
        description: FlexibleTextValue? = nil,
        privateSlotLimit: Int? = nil,
        isPublished: Bool? = false,
        enrollmentStatus: String? = "open"
    ) {
        self.name = name
        self.type = type
        self.price = price
        self.description = description
        self.privateSlotLimit = privateSlotLimit
        self.isPublished = isPublished
        self.enrollmentStatus = enrollmentStatus
    }
}

public struct CreateClassWithCategoryRequest: Codable, Sendable {
    public let categoryId: String?
    public let category: CreateCategoryRequest?
    public let classPayload: NewClassPayload
    public let teacherIds: [String]
    public let schedules: [ScheduleItemRequest]?

    enum CodingKeys: String, CodingKey {
        case categoryId = "category_id"
        case category
        case classPayload = "class"
        case teacherIds = "teacher_ids"
        case schedules
    }

    public init(
        categoryId: String? = nil,
        category: CreateCategoryRequest? = nil,
        classPayload: NewClassPayload,
        teacherIds: [String],
        schedules: [ScheduleItemRequest]? = nil
    ) {
        self.categoryId = categoryId
        self.category = category
        self.classPayload = classPayload
        self.teacherIds = teacherIds
        self.schedules = schedules
    }
}

public struct ClassWithCategoryResponse: Codable, Sendable, Equatable {
    public let classEntity: ClassEntityDTO
    public let category: CategoryDTO
    enum CodingKeys: String, CodingKey {
        case classEntity = "class"
        case category
    }
}

public struct UpdateClassRequest: Codable, Sendable {
    public let categoryId: String?
    public let name: String?
    public let price: Int64?
    public let description: FlexibleTextValue?
    public let privateSlotLimit: Int?
    public let isPublished: Bool?
    public let enrollmentStatus: String?
    public let teacherIds: [String]?

    enum CodingKeys: String, CodingKey {
        case categoryId = "category_id"
        case name, price, description
        case privateSlotLimit = "private_slot_limit"
        case isPublished = "is_published"
        case enrollmentStatus = "enrollment_status"
        case teacherIds = "teacher_ids"
    }

    public init(
        categoryId: String? = nil,
        name: String? = nil,
        price: Int64? = nil,
        description: FlexibleTextValue? = nil,
        privateSlotLimit: Int? = nil,
        isPublished: Bool? = nil,
        enrollmentStatus: String? = nil,
        teacherIds: [String]? = nil
    ) {
        self.categoryId = categoryId
        self.name = name
        self.price = price
        self.description = description
        self.privateSlotLimit = privateSlotLimit
        self.isPublished = isPublished
        self.enrollmentStatus = enrollmentStatus
        self.teacherIds = teacherIds
    }
}

public struct PublishClassRequest: Codable, Sendable {
    public let isPublished: Bool
    enum CodingKeys: String, CodingKey { case isPublished = "is_published" }
    public init(isPublished: Bool) { self.isPublished = isPublished }
}

public struct ClassScheduleDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let classId: String
    public let enrollmentId: String?
    public let tutorId: String?
    public let capacity: Int
    public let location: String?
    public let dayOfWeek: Int
    public let startTime: String
    public let endTime: String
    public let validFrom: String?
    public let validUntil: String?

    enum CodingKeys: String, CodingKey {
        case id
        case classId = "class_id"
        case enrollmentId = "enrollment_id"
        case tutorId = "tutor_id"
        case capacity, location
        case dayOfWeek = "day_of_week"
        case startTime = "start_time"
        case endTime = "end_time"
        case validFrom = "valid_from"
        case validUntil = "valid_until"
    }
}

public struct ScheduleItemRequest: Codable, Sendable {
    public let dayOfWeek: Int
    public let startTime: String
    public let endTime: String
    public let capacity: Int
    public let tutorId: String?
    public let location: String?

    enum CodingKeys: String, CodingKey {
        case dayOfWeek = "day_of_week"
        case startTime = "start_time"
        case endTime = "end_time"
        case capacity
        case tutorId = "tutor_id"
        case location
    }

    public init(dayOfWeek: Int, startTime: String, endTime: String, capacity: Int, tutorId: String? = nil, location: String? = nil) {
        self.dayOfWeek = dayOfWeek
        self.startTime = startTime
        self.endTime = endTime
        self.capacity = capacity
        self.tutorId = tutorId
        self.location = location
    }
}

public struct CreateSchedulesRequest: Codable, Sendable {
    public let classId: String
    public let schedules: [ScheduleItemRequest]
    enum CodingKeys: String, CodingKey {
        case classId = "class_id"
        case schedules
    }
    public init(classId: String, schedules: [ScheduleItemRequest]) {
        self.classId = classId
        self.schedules = schedules
    }
}

public struct CreateSchedulesResponse: Codable, Sendable, Equatable {
    public let schedules: [ClassScheduleDTO]
}

public struct PermanentScheduleUpdateRequest: Codable, Sendable {
    public let oldScheduleId: String
    public let newDayOfWeek: Int
    public let newStartTime: String
    public let newEndTime: String
    public let newCapacity: Int?
    public let newLocation: String?
    public let newTutorId: String?
    public let effectiveDate: String

    enum CodingKeys: String, CodingKey {
        case oldScheduleId = "old_schedule_id"
        case newDayOfWeek = "new_day_of_week"
        case newStartTime = "new_start_time"
        case newEndTime = "new_end_time"
        case newCapacity = "new_capacity"
        case newLocation = "new_location"
        case newTutorId = "new_tutor_id"
        case effectiveDate = "effective_date"
    }

    public init(
        oldScheduleId: String,
        newDayOfWeek: Int,
        newStartTime: String,
        newEndTime: String,
        newCapacity: Int? = nil,
        newLocation: String? = nil,
        newTutorId: String? = nil,
        effectiveDate: String
    ) {
        self.oldScheduleId = oldScheduleId
        self.newDayOfWeek = newDayOfWeek
        self.newStartTime = newStartTime
        self.newEndTime = newEndTime
        self.newCapacity = newCapacity
        self.newLocation = newLocation
        self.newTutorId = newTutorId
        self.effectiveDate = effectiveDate
    }
}

public struct PermanentScheduleUpdateResponse: Codable, Sendable, Equatable {
    public let oldSchedule: ClassScheduleDTO
    public let newSchedule: ClassScheduleDTO
    enum CodingKeys: String, CodingKey {
        case oldSchedule = "old_schedule"
        case newSchedule = "new_schedule"
    }
}

public struct PermanentTutorUpdateRequest: Codable, Sendable {
    public let scheduleId: String
    public let newTutorId: String
    public let effectiveDate: String
    enum CodingKeys: String, CodingKey {
        case scheduleId = "schedule_id"
        case newTutorId = "new_tutor_id"
        case effectiveDate = "effective_date"
    }
    public init(scheduleId: String, newTutorId: String, effectiveDate: String) {
        self.scheduleId = scheduleId
        self.newTutorId = newTutorId
        self.effectiveDate = effectiveDate
    }
}

public struct PermanentTutorUpdateResponse: Codable, Sendable, Equatable {
    public let oldSchedule: ClassScheduleDTO
    public let newSchedule: ClassScheduleDTO
    enum CodingKeys: String, CodingKey {
        case oldSchedule = "old_schedule"
        case newSchedule = "new_schedule"
    }
}

// MARK: - Vouchers

public struct VoucherDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let code: String
    public let discountType: String
    public let discountValue: Double
    public let maxDiscountAmount: Int64?
    public let minTransactionAmount: Int64
    public let maxUses: Int?
    public let currentUses: Int
    public let validFrom: String?
    public let validUntil: String?
    public let isActive: Bool

    enum CodingKeys: String, CodingKey {
        case id, code
        case discountType = "discount_type"
        case discountValue = "discount_value"
        case maxDiscountAmount = "max_discount_amount"
        case minTransactionAmount = "min_transaction_amount"
        case maxUses = "max_uses"
        case currentUses = "current_uses"
        case validFrom = "valid_from"
        case validUntil = "valid_until"
        case isActive = "is_active"
    }
}

public struct CreateVoucherRequest: Codable, Sendable {
    public let code: String
    public let discountType: String
    public let discountValue: Double
    public let maxDiscountAmount: Int64?
    public let minTransactionAmount: Int64
    public let maxUses: Int?
    public let validFrom: String?
    public let validUntil: String?
    public let isActive: Bool

    enum CodingKeys: String, CodingKey {
        case code
        case discountType = "discount_type"
        case discountValue = "discount_value"
        case maxDiscountAmount = "max_discount_amount"
        case minTransactionAmount = "min_transaction_amount"
        case maxUses = "max_uses"
        case validFrom = "valid_from"
        case validUntil = "valid_until"
        case isActive = "is_active"
    }

    public init(
        code: String,
        discountType: String,
        discountValue: Double,
        maxDiscountAmount: Int64? = nil,
        minTransactionAmount: Int64 = 0,
        maxUses: Int? = nil,
        validFrom: String? = nil,
        validUntil: String? = nil,
        isActive: Bool = true
    ) {
        self.code = code
        self.discountType = discountType
        self.discountValue = discountValue
        self.maxDiscountAmount = maxDiscountAmount
        self.minTransactionAmount = minTransactionAmount
        self.maxUses = maxUses
        self.validFrom = validFrom
        self.validUntil = validUntil
        self.isActive = isActive
    }
}

public struct UpdateVoucherRequest: Codable, Sendable {
    public let code: String?
    public let discountType: String?
    public let discountValue: Double?
    public let maxDiscountAmount: Int64?
    public let minTransactionAmount: Int64?
    public let maxUses: Int?
    public let isActive: Bool?

    enum CodingKeys: String, CodingKey {
        case code
        case discountType = "discount_type"
        case discountValue = "discount_value"
        case maxDiscountAmount = "max_discount_amount"
        case minTransactionAmount = "min_transaction_amount"
        case maxUses = "max_uses"
        case isActive = "is_active"
    }

    public init(
        code: String? = nil,
        discountType: String? = nil,
        discountValue: Double? = nil,
        maxDiscountAmount: Int64? = nil,
        minTransactionAmount: Int64? = nil,
        maxUses: Int? = nil,
        isActive: Bool? = nil
    ) {
        self.code = code
        self.discountType = discountType
        self.discountValue = discountValue
        self.maxDiscountAmount = maxDiscountAmount
        self.minTransactionAmount = minTransactionAmount
        self.maxUses = maxUses
        self.isActive = isActive
    }
}

// MARK: - Refunds & Finance

public struct RefundTransactionRequest: Codable, Sendable {
    public let reason: String
    public let transferReference: String
    enum CodingKeys: String, CodingKey {
        case reason
        case transferReference = "transfer_reference"
    }
    public init(reason: String, transferReference: String) {
        self.reason = reason
        self.transferReference = transferReference
    }
}

public struct TransactionRefundDTO: Codable, Sendable, Equatable {
    public let transactionId: String
    public let reason: String
    public let transferReference: String
    enum CodingKeys: String, CodingKey {
        case transactionId = "transaction_id"
        case reason
        case transferReference = "transfer_reference"
    }
}

public struct WalletDTO: Codable, Sendable, Equatable {
    public let availableBalance: Int64
    public let pendingBalance: Int64
    enum CodingKeys: String, CodingKey {
        case availableBalance = "available_balance"
        case pendingBalance = "pending_balance"
    }
}

public struct LedgerEntryDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let referenceId: String
    public let referenceType: String
    public let amount: Int64
    public let entryType: String
    public let description: String?
    public let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case referenceId = "reference_id"
        case referenceType = "reference_type"
        case amount
        case entryType = "entry_type"
        case description
        case createdAt = "created_at"
    }
}

public struct BankAccountDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let bankCode: String
    public let accountNumber: String
    public let accountName: String
    public let isPrimary: Bool
    public let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case bankCode = "bank_code"
        case accountNumber = "account_number"
        case accountName = "account_name"
        case isPrimary = "is_primary"
        case createdAt = "created_at"
    }
}

public struct BankAccountListDataDTO: Codable, Sendable, Equatable {
    public let items: [BankAccountDTO]
}

public struct CreateBankAccountRequest: Codable, Sendable {
    public let bankCode: String
    public let accountNumber: String
    public let accountName: String
    public let isPrimary: Bool

    enum CodingKeys: String, CodingKey {
        case bankCode = "bank_code"
        case accountNumber = "account_number"
        case accountName = "account_name"
        case isPrimary = "is_primary"
    }

    public init(bankCode: String, accountNumber: String, accountName: String, isPrimary: Bool = false) {
        self.bankCode = bankCode
        self.accountNumber = accountNumber
        self.accountName = accountName
        self.isPrimary = isPrimary
    }
}

public struct WithdrawalDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let amount: Int64
    public let adminFee: Int64
    public let netAmount: Int64
    public let status: String
    public let bankCode: String
    public let accountName: String
    public let accountNumber: String
    public let requestedAt: String?
    public let transferReference: String?
    public let rejectReason: String?

    enum CodingKeys: String, CodingKey {
        case id, amount
        case adminFee = "admin_fee"
        case netAmount = "net_amount"
        case status
        case bankCode = "bank_code"
        case accountName = "account_name"
        case accountNumber = "account_number"
        case requestedAt = "requested_at"
        case transferReference = "transfer_reference"
        case rejectReason = "reject_reason"
    }
}

public struct CreateWithdrawalRequest: Codable, Sendable {
    public let amount: Int64
    public let idempotencyKey: String
    public let bankAccountId: String?

    enum CodingKeys: String, CodingKey {
        case amount
        case idempotencyKey = "idempotency_key"
        case bankAccountId = "bank_account_id"
    }

    public init(amount: Int64, idempotencyKey: String, bankAccountId: String? = nil) {
        self.amount = amount
        self.idempotencyKey = idempotencyKey
        self.bankAccountId = bankAccountId
    }
}

// MARK: - Members, Creator Requests, Roles, Permissions & Settings

public struct PermissionDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let description: String?
}

public struct RoleDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let description: String?
    public let tenantId: String?
    public let isSystemRole: Bool
    public let permissions: [PermissionDTO]

    enum CodingKeys: String, CodingKey {
        case id, name, description
        case tenantId = "tenant_id"
        case isSystemRole = "is_system_role"
        case permissions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.description = try c.decodeIfPresent(String.self, forKey: .description)
        self.tenantId = try c.decodeIfPresent(String.self, forKey: .tenantId)
        self.isSystemRole = try c.decodeIfPresent(Bool.self, forKey: .isSystemRole) ?? false
        self.permissions = try c.decodeIfPresent([PermissionDTO].self, forKey: .permissions) ?? []
    }
}

public struct CreateRoleRequest: Codable, Sendable {
    public let name: String
    public let description: String
    public let permissionIds: [String]
    enum CodingKeys: String, CodingKey {
        case name, description
        case permissionIds = "permission_ids"
    }
    public init(name: String, description: String = "", permissionIds: [String]) {
        self.name = name
        self.description = description
        self.permissionIds = permissionIds
    }
}

public struct UpdateRoleRequest: Codable, Sendable {
    public let name: String
    public let description: String
    public let permissionIds: [String]
    enum CodingKeys: String, CodingKey {
        case name, description
        case permissionIds = "permission_ids"
    }
    public init(name: String, description: String = "", permissionIds: [String]) {
        self.name = name
        self.description = description
        self.permissionIds = permissionIds
    }
}

public struct MemberRoleRefDTO: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let isSystemRole: Bool
    enum CodingKeys: String, CodingKey {
        case id, name
        case isSystemRole = "is_system_role"
    }
}

public struct MemberDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let userId: String
    public let tenantId: String
    public let firstName: String
    public let lastName: String
    public let email: String
    public let phone: String?
    public let status: String
    public let role: MemberRoleRefDTO?

    public var fullName: String {
        let joined = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? email : joined
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case tenantId = "tenant_id"
        case firstName = "first_name"
        case lastName = "last_name"
        case email, phone, status, role
    }
}

public struct UpdateMemberRoleRequest: Codable, Sendable {
    public let roleId: String
    enum CodingKeys: String, CodingKey { case roleId = "role_id" }
    public init(roleId: String) { self.roleId = roleId }
}

public struct CreatorRequestDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tenantId: String
    public let targetEmail: String
    public let reason: String
    public let status: String
    public let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case targetEmail = "target_email"
        case reason, status
        case createdAt = "created_at"
    }
}

public struct CreateCreatorRequestPayload: Codable, Sendable {
    public let targetEmail: String
    public let reason: String
    enum CodingKeys: String, CodingKey {
        case targetEmail = "target_email"
        case reason
    }
    public init(targetEmail: String, reason: String) {
        self.targetEmail = targetEmail
        self.reason = reason
    }
}

public struct TenantSettingsDTO: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let status: String
    public let phone: String?
    public let address: String?
    public let about: FlexibleTextValue?

    public var aboutText: String { about?.stringValue ?? "" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.status = try c.decodeIfPresent(String.self, forKey: .status) ?? ""
        self.phone = try c.decodeIfPresent(String.self, forKey: .phone)
        self.address = try c.decodeIfPresent(String.self, forKey: .address)
        self.about = try c.decodeIfPresent(FlexibleTextValue.self, forKey: .about)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, status, phone, address, about
    }
}

public struct UpdateTenantSettingsRequest: Codable, Sendable {
    public let name: String
    public let phone: String?
    public let address: String?
    public let about: FlexibleTextValue?
    public init(name: String, phone: String? = nil, address: String? = nil, about: FlexibleTextValue? = nil) {
        self.name = name
        self.phone = phone
        self.address = address
        self.about = about
    }
}

public struct TenantLocationDTO: Codable, Sendable, Equatable {
    public let address: String
    public let addressFormatted: String?
    public let latitude: Double?
    public let longitude: Double?
    enum CodingKeys: String, CodingKey {
        case address
        case addressFormatted = "address_formatted"
        case latitude, longitude
    }
}

public struct UpdateTenantLocationRequest: Codable, Sendable {
    public let address: String
    public let latitude: Double?
    public let longitude: Double?
    public init(address: String, latitude: Double? = nil, longitude: Double? = nil) {
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
    }
}
