import Foundation

@MainActor
public final class TenantSettingsController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var settings: TenantSettingsDTO?
    @Published public private(set) var location: TenantLocationDTO?
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) { self.api = api }

    public func load(gate: PermissionGate) async {
        guard gate.canViewSettings else {
            errorMessage = "Anda tidak memiliki izin melihat pengaturan lembaga."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            settings = try await api.getTenantSettings()
            location = try? await api.getTenantLocation()
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func saveProfile(name: String, phone: String, address: String, about: String, gate: PermissionGate) async -> Bool {
        guard gate.canUpdateSettings else { return false }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "Nama lembaga wajib diisi."
            return false
        }
        let cleanPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            settings = try await api.updateTenantSettings(
                UpdateTenantSettingsRequest(
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    phone: cleanPhone.isEmpty ? nil : cleanPhone,
                    address: cleanAddress.isEmpty ? nil : cleanAddress,
                    about: FlexibleTextValue.optional(from: about)
                )
            )
            feedbackMessage = "Profil lembaga berhasil disimpan."
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func saveLocation(address: String, latRaw: String, lngRaw: String, gate: PermissionGate) async -> Bool {
        guard gate.canUpdateSettings else { return false }
        let cleanAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanAddress.isEmpty else {
            errorMessage = "Alamat lokasi wajib diisi."
            return false
        }
        let latTrim = latRaw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lngTrim = lngRaw.trimmingCharacters(in: .whitespacesAndNewlines)
        if latTrim.isEmpty != lngTrim.isEmpty {
            errorMessage = "Latitude dan Longitude harus diisi berpasangan."
            return false
        }
        let lat = latTrim.isEmpty ? nil : Double(latTrim)
        let lng = lngTrim.isEmpty ? nil : Double(lngTrim)
        if !latTrim.isEmpty && (lat == nil || lat! < -90 || lat! > 90) {
            errorMessage = "Latitude harus antara -90 hingga 90."
            return false
        }
        if !lngTrim.isEmpty && (lng == nil || lng! < -180 || lng! > 180) {
            errorMessage = "Longitude harus antara -180 hingga 180."
            return false
        }
        do {
            location = try await api.updateTenantLocation(
                UpdateTenantLocationRequest(address: cleanAddress, latitude: lat, longitude: lng)
            )
            feedbackMessage = "Lokasi lembaga berhasil disimpan."
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        settings = nil
        location = nil
        feedbackMessage = nil
        errorMessage = nil
    }
}
