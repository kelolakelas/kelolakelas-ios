import Foundation

@MainActor
public final class InvitationController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var token = ""
    @Published public private(set) var invitation: InvitationVerifyDTO?
    @Published public private(set) var acceptedResult: InvitationAcceptResponse?
    @Published public private(set) var registeredSuccess = false
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    public func verify(token rawToken: String) async {
        let trimmed = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Token undangan tidak valid."
            return
        }
        token = trimmed
        isLoading = true
        errorMessage = nil
        invitation = nil
        acceptedResult = nil
        registeredSuccess = false
        defer { isLoading = false }
        do {
            invitation = try await api.verifyInvitation(token: trimmed)
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func registerNewAccount(firstName: String, lastName: String, password: String) async -> Bool {
        guard !token.isEmpty else { return false }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            _ = try await api.registerWithInvitation(
                InvitationRegisterRequest(
                    token: token,
                    firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                    lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                    password: password
                )
            )
            registeredSuccess = true
            feedbackMessage = "Akun berhasil dibuat dan undangan diterima. Silakan masuk."
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func acceptExistingAccount() async -> InvitationAcceptResponse? {
        guard !token.isEmpty else { return nil }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await api.acceptInvitation(token: token)
            acceptedResult = result
            feedbackMessage = "Undangan berhasil diterima."
            return result
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return nil
        }
    }
}
