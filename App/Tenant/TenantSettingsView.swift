import SwiftUI
import KelolaKelasCore

struct TenantSettingsView: View {
    @ObservedObject var controller: TenantSettingsController
    let gate: PermissionGate

    @State private var name = ""
    @State private var phone = ""
    @State private var address = ""
    @State private var about = ""

    @State private var locAddress = ""
    @State private var latitude = ""
    @State private var longitude = ""

    var body: some View {
        Form {
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }

            Section("Profil Lembaga") {
                TextField("Nama Lembaga", text: $name)
                TextField("Nomor Telepon", text: $phone).keyboardType(.phonePad)
                TextField("Alamat", text: $address)
                TextField("Tentang Lembaga", text: $about, axis: .vertical).lineLimit(3...6)
                if gate.canUpdateSettings {
                    Button("Simpan Profil") {
                        Task { _ = await controller.saveProfile(name: name, phone: phone, address: address, about: about, gate: gate) }
                    }
                    .disabled(name.isEmpty || controller.isLoading)
                }
            }

            Section("Lokasi & Koordinat") {
                TextField("Alamat Lokasi", text: $locAddress)
                TextField("Latitude (opsional)", text: $latitude).keyboardType(.numbersAndPunctuation)
                TextField("Longitude (opsional)", text: $longitude).keyboardType(.numbersAndPunctuation)
                if gate.canUpdateSettings {
                    Button("Simpan Lokasi") {
                        Task { _ = await controller.saveLocation(address: locAddress, latRaw: latitude, lngRaw: longitude, gate: gate) }
                    }
                    .disabled(locAddress.isEmpty || controller.isLoading)
                }
            }
        }
        .navigationTitle("Pengaturan Lembaga")
        .task {
            await controller.load(gate: gate)
            syncFields()
        }
    }

    private func syncFields() {
        name = controller.settings?.name ?? ""
        phone = controller.settings?.phone ?? ""
        address = controller.settings?.address ?? ""
        about = controller.settings?.aboutText ?? ""
        locAddress = controller.location?.address ?? ""
        latitude = controller.location?.latitude.map { String($0) } ?? ""
        longitude = controller.location?.longitude.map { String($0) } ?? ""
    }
}
