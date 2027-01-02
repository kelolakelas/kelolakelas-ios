import SwiftUI
import KelolaKelasCore

struct AuthFlowView: View {
    @ObservedObject var sessionManager: SessionManager
    let initialMessage: String?
    var onOpenCatalog: () -> Void

    var body: some View {
        NavigationStack {
            LoginView(
                sessionManager: sessionManager,
                initialMessage: initialMessage,
                onOpenCatalog: onOpenCatalog
            )
        }
    }
}

struct LoginView: View {
    @ObservedObject var sessionManager: SessionManager
    let initialMessage: String?
    var onOpenCatalog: () -> Void

    @State private var email = ""
    @State private var password = ""

    var body: some View {
        Form {
            Section {
                KelolaKelasBrandHeader(subtitle: "Masuk ke akun Anda")
                    .padding(.vertical, 6)
            }

            if let message = sessionManager.bannerMessage ?? initialMessage {
                Section {
                    FeedbackBanner(
                        message: message,
                        isError: sessionManager.bannerMessage != nil ? sessionManager.bannerIsError : false
                    )
                }
            }

            Section {
                TextField("Email", text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                SecureField("Kata Sandi", text: $password)
            }

            Section {
                Button {
                    Task { await sessionManager.login(email: email, password: password) }
                } label: {
                    if sessionManager.isBusy {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Masuk").frame(maxWidth: .infinity)
                    }
                }
                .disabled(sessionManager.isBusy || email.isEmpty || password.isEmpty)
            }

            Section {
                NavigationLink("Daftar Akun Baru") {
                    RegisterView(sessionManager: sessionManager)
                }
                NavigationLink("Lupa Kata Sandi?") {
                    ForgotPasswordView(sessionManager: sessionManager)
                }
                Button("Jelajahi Katalog Kelas") {
                    onOpenCatalog()
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct RegisterView: View {
    @ObservedObject var sessionManager: SessionManager
    @Environment(\.dismiss) private var dismiss

    @State private var isTenantMode = false
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var email = ""
    @State private var phone = ""
    @State private var password = ""
    @State private var tenantName = ""
    @State private var tenantPhone = ""
    @State private var tenantAddress = ""

    var body: some View {
        Form {
            Picker("Jenis Akun", selection: $isTenantMode) {
                Text("Orang Tua").tag(false)
                Text("Lembaga").tag(true)
            }
            .pickerStyle(.segmented)

            if let msg = sessionManager.bannerMessage {
                FeedbackBanner(message: msg, isError: sessionManager.bannerIsError)
            }

            if isTenantMode {
                Section("Informasi Lembaga") {
                    TextField("Nama Lembaga", text: $tenantName)
                    TextField("Telepon Lembaga (opsional)", text: $tenantPhone)
                        .keyboardType(.phonePad)
                    TextField("Alamat Lembaga (opsional)", text: $tenantAddress)
                }
            }

            Section("Data Diri") {
                TextField("Nama Depan", text: $firstName)
                TextField("Nama Belakang", text: $lastName)
                TextField("Email", text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                TextField("Nomor HP (opsional)", text: $phone)
                    .keyboardType(.phonePad)
                SecureField("Kata Sandi (min. 6 karakter)", text: $password)
            }

            Section {
                Button("Daftar") {
                    Task {
                        let ok: Bool
                        if isTenantMode {
                            let cleanPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
                            let cleanTPhone = tenantPhone.trimmingCharacters(in: .whitespacesAndNewlines)
                            let cleanTAddr = tenantAddress.trimmingCharacters(in: .whitespacesAndNewlines)
                            ok = await sessionManager.registerTenant(
                                RegisterTenantRequest(
                                    email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                                    password: password,
                                    firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                                    lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                                    phone: cleanPhone.isEmpty ? nil : cleanPhone,
                                    tenantName: tenantName.trimmingCharacters(in: .whitespacesAndNewlines),
                                    tenantPhone: cleanTPhone.isEmpty ? nil : cleanTPhone,
                                    tenantAddress: cleanTAddr.isEmpty ? nil : cleanTAddr
                                )
                            )
                        } else {
                            ok = await sessionManager.registerParent(
                                email: email,
                                password: password,
                                firstName: firstName,
                                lastName: lastName,
                                phone: phone.isEmpty ? nil : phone
                            )
                        }
                        if ok && !isTenantMode { dismiss() }
                    }
                }
                .disabled(sessionManager.isBusy || firstName.isEmpty || email.isEmpty || password.count < 6 || (isTenantMode && tenantName.isEmpty))
            }
        }
        .navigationTitle("Daftar Akun")
        .onAppear { sessionManager.clearBanner() }
    }
}

struct ForgotPasswordView: View {
    @ObservedObject var sessionManager: SessionManager
    @State private var email = ""

    var body: some View {
        Form {
            if let msg = sessionManager.bannerMessage {
                FeedbackBanner(message: msg, isError: sessionManager.bannerIsError)
            }
            TextField("Email terdaftar", text: $email)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
            Button("Kirim Tautan Reset") {
                Task { _ = await sessionManager.requestPasswordReset(email: email) }
            }
            .disabled(sessionManager.isBusy || email.isEmpty)
        }
        .navigationTitle("Lupa Kata Sandi")
        .onAppear { sessionManager.clearBanner() }
    }
}

struct ResetPasswordView: View {
    let token: String
    @ObservedObject var sessionManager: SessionManager
    let onDone: () -> Void

    @State private var password = ""
    @State private var confirm = ""

    var body: some View {
        NavigationStack {
            Form {
                if let msg = sessionManager.bannerMessage {
                    FeedbackBanner(message: msg, isError: sessionManager.bannerIsError)
                }
                SecureField("Kata Sandi Baru", text: $password)
                SecureField("Konfirmasi Kata Sandi", text: $confirm)
                Button("Simpan Kata Sandi") {
                    Task {
                        if await sessionManager.confirmPasswordReset(token: token, password: password) {
                            onDone()
                        }
                    }
                }
                .disabled(sessionManager.isBusy || password.count < 6 || password != confirm)
            }
            .navigationTitle("Atur Ulang Kata Sandi")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Tutup", action: onDone)
                }
            }
        }
    }
}

struct InvitationView: View {
    let token: String
    @ObservedObject var sessionManager: SessionManager
    let onDone: () -> Void

    @StateObject private var controller: InvitationController
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var password = ""

    init(token: String, sessionManager: SessionManager, onDone: @escaping () -> Void) {
        self.token = token
        self.sessionManager = sessionManager
        self.onDone = onDone
        _controller = StateObject(wrappedValue: InvitationController(api: sessionManager.apiClient))
    }

    var body: some View {
        NavigationStack {
            Form {
                if controller.isLoading { ProgressView() }
                if let err = controller.errorMessage {
                    FeedbackBanner(message: err, isError: true)
                }
                if let msg = controller.feedbackMessage {
                    FeedbackBanner(message: msg, isError: false)
                }
                if let inv = controller.invitation {
                    Section("Detail Undangan") {
                        Text(inv.tenantName.isEmpty ? "Lembaga" : inv.tenantName).font(.headline)
                        Text("Role: \(inv.roleName)")
                        Text("Email: \(inv.email)").font(.footnote).foregroundStyle(.secondary)
                    }

                    if let accepted = controller.acceptedResult {
                        Button("Masuk ke Lembaga") {
                            Task {
                                await sessionManager.refreshAfterInvitationAccepted(tenantId: accepted.tenantId)
                                onDone()
                            }
                        }
                    } else if controller.registeredSuccess {
                        Button("Ke Halaman Masuk") {
                            sessionManager.setInfoBanner("Akun berhasil dibuat. Silakan masuk.")
                            onDone()
                        }
                    } else if inv.existingAccount {
                        if sessionManager.isAuthenticated {
                            Button("Terima Undangan") {
                                Task { _ = await controller.acceptExistingAccount() }
                            }
                        } else {
                            Text("Email ini sudah memiliki akun. Masuk terlebih dahulu untuk menerima undangan.")
                                .font(.footnote)
                            Button("Masuk Terlebih Dahulu", action: onDone)
                        }
                    } else {
                        Section("Buat Akun Baru") {
                            TextField("Nama Depan", text: $firstName)
                            TextField("Nama Belakang", text: $lastName)
                            SecureField("Kata Sandi (min. 6 karakter)", text: $password)
                            Button("Buat Akun & Terima Undangan") {
                                Task { _ = await controller.registerNewAccount(firstName: firstName, lastName: lastName, password: password) }
                            }
                            .disabled(firstName.isEmpty || password.count < 6 || controller.isLoading)
                        }
                    }
                }
            }
            .navigationTitle("Undangan Lembaga")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Tutup", action: onDone)
                }
            }
            .task(id: token) {
                await controller.verify(token: token)
            }
        }
    }
}

struct PlatformAdminWebOnlyView: View {
    let user: AuthMeResponse
    @ObservedObject var sessionManager: SessionManager
    @State private var showSafari = false

    private var platformURL: URL {
        sessionManager.apiClient.configuration.webBaseURL.appendingPathComponent("platform/login")
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                KelolaKelasBrandHeader(subtitle: "Portal Admin Platform")
                Text("Halo, \(user.fullName)").font(.headline)
                Text("Pengelolaan Admin Platform (2FA TOTP, konfigurasi biaya, persetujuan Creator & penarikan) hanya tersedia melalui portal Web.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Buka Portal Platform di Web") {
                    showSafari = true
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                Button("Keluar", role: .destructive) {
                    Task { await sessionManager.logout() }
                }
                .frame(maxWidth: .infinity)
                Spacer()
            }
            .padding()
            .sheet(isPresented: $showSafari) {
                SafariWebView(url: platformURL)
            }
        }
    }
}
