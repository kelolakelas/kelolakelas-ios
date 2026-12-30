import KelolaKelasCore
import SwiftUI

struct AuthFlowView: View {
    @ObservedObject var sessionManager: SessionManager
    let initialBanner: String?

    @State private var showingRegister = false
    @State private var showingForgotPassword = false

    var body: some View {
        NavigationStack {
            LoginView(
                sessionManager: sessionManager,
                initialBanner: initialBanner,
                onOpenRegister: { showingRegister = true },
                onOpenForgotPassword: { showingForgotPassword = true }
            )
            .navigationDestination(isPresented: $showingRegister) {
                RegisterView(sessionManager: sessionManager)
            }
            .navigationDestination(isPresented: $showingForgotPassword) {
                ForgotPasswordView(sessionManager: sessionManager)
            }
        }
    }
}

struct LoginView: View {
    @ObservedObject var sessionManager: SessionManager
    let initialBanner: String?
    let onOpenRegister: () -> Void
    let onOpenForgotPassword: () -> Void

    @State private var email = ""
    @State private var password = ""

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("KelolaKelas")
                        .font(.largeTitle.bold())
                    Text("Satu aplikasi untuk Orang Tua, Pengajar, dan Admin.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            }

            if let message = sessionManager.bannerMessage ?? initialBanner {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section("Masuk ke Akun") {
                TextField("Email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Kata sandi", text: $password)
                    .textContentType(.password)
            }

            Section {
                Button {
                    Task { await sessionManager.login(email: email, password: password) }
                } label: {
                    HStack {
                        Spacer()
                        if sessionManager.isBusy {
                            ProgressView()
                        } else {
                            Text("Masuk").bold()
                        }
                        Spacer()
                    }
                }
                .disabled(sessionManager.isBusy || email.isEmpty || password.isEmpty)

                Button("Lupa kata sandi?", action: onOpenForgotPassword)
                Button("Belum punya akun? Daftar", action: onOpenRegister)
            }
        }
        .navigationTitle("Masuk")
        .navigationBarHidden(true)
    }
}

struct RegisterView: View {
    @ObservedObject var sessionManager: SessionManager
    @Environment(\.dismiss) private var dismiss

    @State private var isParent = true
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var password = ""
    @State private var tenantName = ""
    @State private var tenantPhone = ""
    @State private var tenantAddress = ""

    var body: some View {
        Form {
            Section("Jenis Akun") {
                Picker("Peran", selection: $isParent) {
                    Text("Orang Tua").tag(true)
                    Text("Organisasi / Les").tag(false)
                }
                .pickerStyle(.segmented)
            }

            if let message = sessionManager.bannerMessage {
                Section {
                    Text(message).font(.footnote)
                }
            }

            Section("Data Diri") {
                TextField("Nama depan", text: $firstName)
                TextField("Nama belakang", text: $lastName)
                TextField("Nomor HP (opsional)", text: $phone)
                    .keyboardType(.phonePad)
                TextField("Email", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Kata sandi (min. 6 karakter)", text: $password)
            }

            if !isParent {
                Section("Data Organisasi") {
                    TextField("Nama organisasi / bimbel", text: $tenantName)
                    TextField("Telepon organisasi (opsional)", text: $tenantPhone)
                        .keyboardType(.phonePad)
                    TextField("Alamat (opsional)", text: $tenantAddress)
                }
            }

            Section {
                Button {
                    Task {
                        let ok: Bool
                        if isParent {
                            ok = await sessionManager.registerParent(
                                email: email,
                                password: password,
                                firstName: firstName,
                                lastName: lastName,
                                phone: phone.isEmpty ? nil : phone
                            )
                            if ok { dismiss() }
                        } else {
                            ok = await sessionManager.registerTenant(
                                RegisterTenantRequest(
                                    email: email,
                                    password: password,
                                    firstName: firstName,
                                    lastName: lastName,
                                    phone: phone.isEmpty ? nil : phone,
                                    tenantName: tenantName,
                                    tenantPhone: tenantPhone.isEmpty ? nil : tenantPhone,
                                    tenantAddress: tenantAddress.isEmpty ? nil : tenantAddress
                                )
                            )
                            if ok { dismiss() }
                        }
                    }
                } label: {
                    HStack {
                        Spacer()
                        if sessionManager.isBusy {
                            ProgressView()
                        } else {
                            Text("Daftar").bold()
                        }
                        Spacer()
                    }
                }
                .disabled(
                    sessionManager.isBusy ||
                        firstName.isEmpty ||
                        lastName.isEmpty ||
                        email.isEmpty ||
                        password.count < 6 ||
                        (!isParent && tenantName.isEmpty)
                )
            }
        }
        .navigationTitle("Daftar")
    }
}

struct ForgotPasswordView: View {
    @ObservedObject var sessionManager: SessionManager
    @State private var email = ""

    var body: some View {
        Form {
            Section {
                Text("Masukkan email akun Anda. Jika terdaftar, kami akan mengirim tautan untuk mengatur ulang kata sandi.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let message = sessionManager.bannerMessage {
                Section {
                    Text(message).font(.footnote)
                }
            }
            Section {
                TextField("Email", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Kirim Tautan Reset") {
                    Task { _ = await sessionManager.requestPasswordReset(email: email) }
                }
                .disabled(sessionManager.isBusy || email.isEmpty)
            }
        }
        .navigationTitle("Lupa Kata Sandi")
    }
}

struct ResetPasswordView: View {
    @ObservedObject var sessionManager: SessionManager
    let token: String
    @State private var newPassword = ""

    var body: some View {
        NavigationStack {
            Form {
                if let message = sessionManager.bannerMessage {
                    Section {
                        Text(message).font(.footnote).foregroundStyle(.red)
                    }
                }
                Section("Atur Ulang Kata Sandi") {
                    SecureField("Kata sandi baru (min. 6 karakter)", text: $newPassword)
                    Button("Simpan Kata Sandi Baru") {
                        Task { _ = await sessionManager.confirmPasswordReset(token: token, password: newPassword) }
                    }
                    .disabled(sessionManager.isBusy || newPassword.count < 6)
                }
                Section {
                    Button("Batal") {
                        sessionManager.deepLinkRouter.clearActiveRoute()
                    }
                }
            }
            .navigationTitle("Reset Password")
        }
    }
}
