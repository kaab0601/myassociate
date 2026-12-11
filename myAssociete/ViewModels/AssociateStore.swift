import Foundation
import Observation

@MainActor
@Observable
final class AssociateStore {
    var business: Business
    var contacts: [Contact]
    var leads: [Lead]
    var conversations: [Conversation]
    var messages: [Message]
    var appointments: [Appointment]
    var activities: [ActivityEvent]

    var isLoading = false
    var errorMessage: String?

    var modeBannerText: String
    var isLiveMode: Bool

    var configuredBusinessID: String {
        (Bundle.main.object(forInfoDictionaryKey: "BUSINESS_ID") as? String) ?? "Not set"
    }

    var hasValidConfiguredBusinessID: Bool {
        UUID(uuidString: configuredBusinessID) != nil
    }

    private let repository: any AssociateRepositoryProtocol
    private var observationTask: Task<Void, Never>?

    init(repository: any AssociateRepositoryProtocol = AssociateRepositoryFactory.makeDefault()) {
        self.repository = repository
        self.modeBannerText = repository.modeBannerText
        self.isLiveMode = repository.isLiveMode

        let now = Date()
        let preset: IndustryPreset = .salon
        self.business = Business(
            id: UUID(),
            name: "myAssociate",
            industryPreset: preset,
            ownerPhone: "",
            twilioNumber: "",
            missedCallTemplate: preset.defaultMissedCallTemplate,
            ivrGreetingTemplate: preset.defaultIVRGreetingTemplate,
            createdAt: now
        )
        self.contacts = []
        self.leads = []
        self.conversations = []
        self.messages = []
        self.appointments = []
        self.activities = []

        self.needsSignIn = repository.requiresSignIn

        Task { @MainActor [weak self] in
            guard let self else { return }
            if repository.requiresSignIn {
                needsSignIn = !(await repository.hasSession())
            }
            if !needsSignIn {
                await startLoading()
            }
        }
    }

    var needsSignIn: Bool
    var isSigningIn = false
    var signInError: String?

    func signIn(email: String, password: String) async {
        isSigningIn = true
        signInError = nil
        do {
            try await repository.signIn(email: email, password: password)
            needsSignIn = false
            await startLoading()
        } catch {
            signInError = error.localizedDescription
        }
        isSigningIn = false
    }

    func signOut() async {
        observationTask?.cancel()
        observationTask = nil
        try? await repository.signOut()
        contacts = []
        leads = []
        conversations = []
        messages = []
        appointments = []
        activities = []
        needsSignIn = true
    }

    private func startLoading() async {
        observationTask?.cancel()
        observationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for await snapshot in repository.observeSnapshotChanges() {
                apply(snapshot)
            }
        }
        await refresh()
    }

    var preset: IndustryPreset { business.industryPreset }

    var sortedConversations: [Conversation] {
        conversations.sorted {
            let lhs = $0.lastMessageAt ?? $0.createdAt
            let rhs = $1.lastMessageAt ?? $1.createdAt
            return lhs > rhs
        }
    }

    var todayAppointments: [Appointment] {
        appointments
            .filter { Calendar.current.isDateInToday($0.startTime) }
            .sorted { $0.startTime < $1.startTime }
    }

    var tomorrowAppointments: [Appointment] {
        appointments
            .filter { Calendar.current.isDateInTomorrow($0.startTime) }
            .sorted { $0.startTime < $1.startTime }
    }

    func lead(for conversation: Conversation) -> Lead? {
        guard let leadID = conversation.leadID else { return nil }
        return leads.first(where: { $0.id == leadID })
    }

    func contact(for conversation: Conversation) -> Contact? {
        contacts.first(where: { $0.id == conversation.contactID })
    }

    func contact(for appointment: Appointment) -> Contact? {
        contacts.first(where: { $0.id == appointment.contactID })
    }

    func conversation(for leadID: UUID) -> Conversation? {
        conversations.first(where: { $0.leadID == leadID })
    }

    func timeline(for conversationID: UUID) -> [TimelineItem] {
        guard let conversation = conversations.first(where: { $0.id == conversationID }) else { return [] }

        let messageItems = messages
            .filter { $0.conversationID == conversationID }
            .map(TimelineItem.message)

        let activityItems = activities
            .filter { $0.contactID == conversation.contactID }
            .map(TimelineItem.activity)

        return (messageItems + activityItems).sorted { $0.createdAt < $1.createdAt }
    }

    func markConversationRead(_ conversationID: UUID) {
        guard let index = conversations.firstIndex(where: { $0.id == conversationID }) else { return }
        conversations[index].unreadCount = 0
    }

    func refresh() async {
        isLoading = true
        errorMessage = nil
        do {
            let snapshot = try await repository.fetchSnapshot()
            apply(snapshot)
        } catch {
            showError(error, fallback: "Could not load workspace data.")
        }
        isLoading = false
    }

    func simulateMissedCall(name: String, phone: String, incomingReply: String?) {
        Task {
            do {
                try await repository.simulateMissedCall(
                    businessID: business.id,
                    name: name,
                    phone: phone,
                    incomingReply: incomingReply
                )
            } catch {
                showError(error, fallback: "Missed-call simulation failed.")
            }
        }
    }

    func sendOwnerReply(conversationID: UUID, text: String) {
        Task {
            do {
                try await repository.sendOwnerReply(conversationID: conversationID, text: text)
            } catch {
                showError(error, fallback: "Could not send SMS reply.")
            }
        }
    }

    func addInternalNote(contactID: UUID, text: String) {
        Task {
            do {
                try await repository.addInternalNote(contactID: contactID, text: text)
            } catch {
                showError(error, fallback: "Could not add note.")
            }
        }
    }

    func updateLeadStatus(leadID: UUID, status: LeadStatus) {
        Task {
            do {
                try await repository.updateLeadStatus(leadID: leadID, status: status)
            } catch {
                showError(error, fallback: "Could not update lead status.")
            }
        }
    }

    func bookAppointmentFromLead(
        leadID: UUID,
        serviceOrJob: String,
        assignee: String,
        context: String,
        startTime: Date,
        duration: Int
    ) {
        Task {
            do {
                try await repository.bookAppointmentFromLead(
                    leadID: leadID,
                    serviceOrJob: serviceOrJob,
                    assignee: assignee,
                    context: context,
                    startTime: startTime,
                    duration: duration
                )
            } catch {
                showError(error, fallback: "Could not book appointment.")
            }
        }
    }

    func triggerConfirmationCall(appointmentID: UUID) {
        Task {
            do {
                try await repository.triggerConfirmationCall(appointmentID: appointmentID)
            } catch {
                showError(error, fallback: "Could not trigger confirmation call.")
            }
        }
    }

    func simulateConfirmationKeypress(appointmentID: UUID, keypress: Int) {
        Task {
            do {
                try await repository.simulateConfirmationKeypress(appointmentID: appointmentID, keypress: keypress)
            } catch {
                showError(error, fallback: "Could not apply call keypress.")
            }
        }
    }

    func switchPreset(_ preset: IndustryPreset) {
        Task {
            do {
                try await repository.switchPreset(preset)
            } catch {
                showError(error, fallback: "Could not switch preset.")
            }
        }
    }

    func updateBusinessName(_ name: String) {
        Task {
            do {
                try await repository.updateBusinessName(name)
            } catch {
                showError(error, fallback: "Could not save business name.")
            }
        }
    }

    func updateMissedCallTemplate(_ template: String) {
        Task {
            do {
                try await repository.updateMissedCallTemplate(template)
            } catch {
                showError(error, fallback: "Could not save auto-text template.")
            }
        }
    }

    private func apply(_ snapshot: AssociateSnapshot) {
        business = snapshot.business
        contacts = snapshot.contacts
        leads = snapshot.leads
        conversations = snapshot.conversations
        messages = snapshot.messages
        appointments = snapshot.appointments
        activities = snapshot.activities
    }

    private func showError(_ error: Error, fallback: String) {
        let details = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        if details.isEmpty || details == "The operation couldn't be completed." {
            errorMessage = fallback
        } else {
            errorMessage = details
        }
    }
}
