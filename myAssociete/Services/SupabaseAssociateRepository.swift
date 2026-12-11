import Foundation

#if canImport(Supabase)
import Supabase

actor SupabaseAssociateRepository: AssociateRepositoryProtocol {
    private let client: SupabaseClient
    private let supabaseURL: URL
    private let anonKey: String
    private let businessID: UUID

    nonisolated var modeBannerText: String { "Live Supabase Mode" }
    nonisolated var isLiveMode: Bool { true }

    init(client: SupabaseClient, supabaseURL: URL, anonKey: String, businessID: UUID) {
        self.client = client
        self.supabaseURL = supabaseURL
        self.anonKey = anonKey
        self.businessID = businessID
    }

    static func makeIfConfigured(bundle: Bundle = .main) -> (any AssociateRepositoryProtocol)? {
        guard
            let urlString = bundle.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
            let anonKey = bundle.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String,
            let businessIDString = bundle.object(forInfoDictionaryKey: "BUSINESS_ID") as? String,
            let businessID = UUID(uuidString: businessIDString),
            let url = URL(string: urlString),
            !anonKey.isEmpty
        else {
            return nil
        }

        let usingPlaceholderURL = urlString.contains("YOUR-PROJECT-REF")
        let usingPlaceholderKey = anonKey.contains("YOUR_SUPABASE_ANON_KEY")
        if usingPlaceholderURL || usingPlaceholderKey {
            return nil
        }

        let client = SupabaseClient(supabaseURL: url, supabaseKey: anonKey)
        return SupabaseAssociateRepository(client: client, supabaseURL: url, anonKey: anonKey, businessID: businessID)
    }

    func fetchSnapshot() async throws -> AssociateSnapshot {
        let business = try await withStep("load business") {
            let businesses: [Business] = try await client
                .from("businesses")
                .select("*")
                .eq("id", value: businessID.uuidString)
                .execute()
                .value

            guard let business = businesses.first else {
                throw RepositoryError.missingBusiness(id: businessID.uuidString)
            }
            return business
        }

        async let contacts: [Contact] = client
            .from("contacts")
            .select("*")
            .eq("business_id", value: business.id.uuidString)
            .execute()
            .value

        async let leads: [Lead] = client
            .from("leads")
            .select("*")
            .eq("business_id", value: business.id.uuidString)
            .execute()
            .value

        let conversations: [Conversation] = try await withStep("load conversations") {
            try await client
                .from("conversations")
                .select("*")
                .eq("business_id", value: business.id.uuidString)
                .execute()
                .value
        }

        let conversationIDs = conversations.map { $0.id.uuidString }
        let messages: [Message]
        if conversationIDs.isEmpty {
            messages = []
        } else {
            messages = try await withStep("load messages") {
                try await client
                    .from("messages")
                    .select("*")
                    .in("conversation_id", values: conversationIDs)
                    .execute()
                    .value
            }
        }

        async let appointments: [Appointment] = client
            .from("appointments")
            .select("*")
            .eq("business_id", value: business.id.uuidString)
            .execute()
            .value

        async let activities: [ActivityEvent] = client
            .from("activities")
            .select("*")
            .eq("business_id", value: business.id.uuidString)
            .execute()
            .value

        return try await AssociateSnapshot(
            business: business,
            contacts: contacts,
            leads: leads,
            conversations: conversations,
            messages: messages,
            appointments: appointments,
            activities: activities
        )
    }

    func observeSnapshotChanges() -> AsyncStream<AssociateSnapshot> {
        AsyncStream { continuation in
            Task {
                if let initial = try? await self.fetchSnapshot() {
                    continuation.yield(initial)
                }
            }

            let channel = client.channel("public:drop1")
                .onPostgresChange(AnyAction.self, schema: "public", table: "leads") { _ in
                    Task { await self.refresh(continuation: continuation) }
                }
                .onPostgresChange(AnyAction.self, schema: "public", table: "conversations") { _ in
                    Task { await self.refresh(continuation: continuation) }
                }
                .onPostgresChange(AnyAction.self, schema: "public", table: "messages") { _ in
                    Task { await self.refresh(continuation: continuation) }
                }
                .onPostgresChange(AnyAction.self, schema: "public", table: "appointments") { _ in
                    Task { await self.refresh(continuation: continuation) }
                }
                .onPostgresChange(AnyAction.self, schema: "public", table: "activities") { _ in
                    Task { await self.refresh(continuation: continuation) }
                }

            Task {
                await channel.subscribe()
            }

            continuation.onTermination = { _ in
                Task {
                    await self.client.removeChannel(channel)
                }
            }
        }
    }

    func simulateMissedCall(businessID: UUID, name: String, phone: String, incomingReply: String?) async throws {
        let payload: [String: String] = [
            "business_id": businessID.uuidString,
            "From": phone,
            "CallerName": name,
            "incoming_reply": incomingReply ?? ""
        ]
        _ = try await invoke(function: "twilio-missed-call", json: payload)
    }

    func sendOwnerReply(conversationID: UUID, text: String) async throws {
        let payload: [String: String] = [
            "conversation_id": conversationID.uuidString,
            "text": text
        ]
        _ = try await invoke(function: "twilio-send-sms", json: payload)
    }

    func addInternalNote(contactID: UUID, text: String) async throws {
        guard let lead = try await leadForContact(contactID) else {
            throw RepositoryError.recordNotFound("lead for contact \(contactID.uuidString)")
        }
        try await withStep("add internal note") {
            try await client.from("activities").insert([
                "business_id": lead.businessID.uuidString,
                "contact_id": contactID.uuidString,
                "lead_id": lead.id.uuidString,
                "event_type": ActivityEventType.noteAdded.rawValue,
                "description": text,
                "metadata": [:] as [String: String]
            ]).execute()
        }
    }

    func updateLeadStatus(leadID: UUID, status: LeadStatus) async throws {
        try await client
            .from("leads")
            .update(["status": status.rawValue, "updated_at": ISO8601DateFormatter().string(from: Date())])
            .eq("id", value: leadID.uuidString)
            .execute()
    }

    func bookAppointmentFromLead(
        leadID: UUID,
        serviceOrJob: String,
        assignee: String,
        context: String,
        startTime: Date,
        duration: Int
    ) async throws {
        let leads: [Lead] = try await withStep("load lead for booking") {
            try await client
                .from("leads")
                .select("*")
                .eq("id", value: leadID.uuidString)
                .execute()
                .value
        }
        guard let lead = leads.first else {
            throw RepositoryError.recordNotFound("lead \(leadID.uuidString)")
        }

        try await client
            .from("appointments")
            .insert([
                "business_id": lead.businessID.uuidString,
                "contact_id": lead.contactID.uuidString,
                "lead_id": lead.id.uuidString,
                "service_or_job": serviceOrJob,
                "assignee_name": assignee,
                "context_detail": context,
                "start_time": ISO8601DateFormatter().string(from: startTime),
                "duration_minutes": duration,
                "status": AppointmentStatus.scheduled.rawValue
            ])
            .execute()

        try await updateLeadStatus(leadID: lead.id, status: .booked)
    }

    func triggerConfirmationCall(appointmentID: UUID) async throws {
        let payload: [String: String] = ["appointment_id": appointmentID.uuidString]
        _ = try await invoke(function: "twilio-confirmation-call", json: payload)
    }

    func simulateConfirmationKeypress(appointmentID: UUID, keypress: Int) async throws {
        let payload: [String: String] = [
            "appointment_id": appointmentID.uuidString,
            "Digits": String(keypress)
        ]
        _ = try await invoke(function: "twilio-confirmation-call", json: payload)
    }

    func switchPreset(_ preset: IndustryPreset) async throws {
        try await client
            .from("businesses")
            .update([
                "industry_preset": preset.rawValue,
                "missed_call_template": preset.defaultMissedCallTemplate,
                "ivr_greeting_template": preset.defaultIVRGreetingTemplate
            ])
            .eq("id", value: businessID.uuidString)
            .execute()
    }

    func updateBusinessName(_ name: String) async throws {
        try await client
            .from("businesses")
            .update(["name": name])
            .eq("id", value: businessID.uuidString)
            .execute()
    }

    func updateMissedCallTemplate(_ template: String) async throws {
        try await client
            .from("businesses")
            .update(["missed_call_template": template])
            .eq("id", value: businessID.uuidString)
            .execute()
    }

    private func refresh(continuation: AsyncStream<AssociateSnapshot>.Continuation) async {
        if let snapshot = try? await fetchSnapshot() {
            continuation.yield(snapshot)
        }
    }

    nonisolated var requiresSignIn: Bool { true }

    func hasSession() async -> Bool {
        (try? await client.auth.session) != nil
    }

    func signIn(email: String, password: String) async throws {
        try await withStep("sign in") {
            _ = try await client.auth.signIn(email: email, password: password)
        }
    }

    func signOut() async throws {
        try await client.auth.signOut()
    }

    private func invoke(function: String, json: [String: String]) async throws -> Data {
        let session: Session
        do {
            session = try await client.auth.session
        } catch {
            throw RepositoryError.invalidResponse("Sign in required before calling \(function).")
        }
        let url = supabaseURL.appendingPathComponent("functions/v1/\(function)")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: json, options: [])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw RepositoryError.invalidResponse("Edge Function \(function) returned a non-HTTP response")
        }

        guard 200..<300 ~= http.statusCode else {
            let details = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            throw RepositoryError.edgeFunctionFailed(
                function: function,
                statusCode: http.statusCode,
                details: (details?.isEmpty == false ? details : nil)
            )
        }
        return data
    }

    private func leadForContact(_ contactID: UUID) async throws -> Lead? {
        let leads: [Lead] = try await client
            .from("leads")
            .select("*")
            .eq("contact_id", value: contactID.uuidString)
            .order("updated_at", ascending: false)
            .limit(1)
            .execute()
            .value
        return leads.first
    }

    private func withStep<T>(
        _ step: String,
        operation: () async throws -> T
    ) async throws -> T {
        do {
            return try await operation()
        } catch let error as RepositoryError {
            throw error
        } catch {
            throw RepositoryError.stepFailed(step: step, reason: error.localizedDescription)
        }
    }
}

private enum RepositoryError: Error, LocalizedError {
    case missingBusiness(id: String)
    case recordNotFound(String)
    case edgeFunctionFailed(function: String, statusCode: Int, details: String?)
    case invalidResponse(String)
    case stepFailed(step: String, reason: String)

    var errorDescription: String? {
        switch self {
        case let .missingBusiness(id):
            return "Live mode business not found for BUSINESS_ID: \(id)."
        case let .recordNotFound(record):
            return "Required record not found: \(record)."
        case let .edgeFunctionFailed(function, statusCode, details):
            if let details {
                return "\(function) failed (HTTP \(statusCode)): \(details)"
            }
            return "\(function) failed (HTTP \(statusCode))."
        case let .invalidResponse(reason):
            return reason
        case let .stepFailed(step, reason):
            return "Live sync failed during \(step): \(reason)"
        }
    }
}

#else

enum SupabaseAssociateRepository {
    static func makeIfConfigured(bundle: Bundle = .main) -> (any AssociateRepositoryProtocol)? {
        nil
    }
}

#endif
