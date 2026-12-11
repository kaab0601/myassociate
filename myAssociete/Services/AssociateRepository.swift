import Foundation

protocol AssociateRepositoryProtocol: Sendable {
    var modeBannerText: String { get }
    var isLiveMode: Bool { get }

    func fetchSnapshot() async throws -> AssociateSnapshot
    func observeSnapshotChanges() -> AsyncStream<AssociateSnapshot>

    func simulateMissedCall(businessID: UUID, name: String, phone: String, incomingReply: String?) async throws
    func sendOwnerReply(conversationID: UUID, text: String) async throws
    func addInternalNote(contactID: UUID, text: String) async throws
    func updateLeadStatus(leadID: UUID, status: LeadStatus) async throws
    func bookAppointmentFromLead(
        leadID: UUID,
        serviceOrJob: String,
        assignee: String,
        context: String,
        startTime: Date,
        duration: Int
    ) async throws
    func triggerConfirmationCall(appointmentID: UUID) async throws
    func simulateConfirmationKeypress(appointmentID: UUID, keypress: Int) async throws
    func switchPreset(_ preset: IndustryPreset) async throws
    func updateBusinessName(_ name: String) async throws
    func updateMissedCallTemplate(_ template: String) async throws

    /// Live mode requires an owner session; Mock Mode does not.
    var requiresSignIn: Bool { get }
    func hasSession() async -> Bool
    func signIn(email: String, password: String) async throws
    func signOut() async throws
}

extension AssociateRepositoryProtocol {
    var requiresSignIn: Bool { false }
    func hasSession() async -> Bool { true }
    func signIn(email: String, password: String) async throws {}
    func signOut() async throws {}
}

enum AssociateRepositoryFactory {
    static func makeDefault() -> any AssociateRepositoryProtocol {
        #if canImport(Supabase)
        if let liveRepository = SupabaseAssociateRepository.makeIfConfigured() {
            return liveRepository
        }
        #endif
        return MockAssociateRepository()
    }
}
