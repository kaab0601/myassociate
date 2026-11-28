import Foundation

actor MockAssociateRepository: AssociateRepositoryProtocol {
    private var snapshot: AssociateSnapshot
    private var continuations: [AsyncStream<AssociateSnapshot>.Continuation] = []

    nonisolated var modeBannerText: String { "Local Mock Mode" }
    nonisolated var isLiveMode: Bool { false }

    init(now: Date = Date()) {
        snapshot = Self.seed(now: now)
    }

    func fetchSnapshot() async throws -> AssociateSnapshot {
        snapshot
    }

    nonisolated func observeSnapshotChanges() -> AsyncStream<AssociateSnapshot> {
        AsyncStream { continuation in
            Task {
                let current = await self.snapshot
                continuation.yield(current)
                await self.appendContinuation(continuation)
            }
        }
    }

    func simulateMissedCall(businessID: UUID, name: String, phone: String, incomingReply: String?) async throws {
        guard snapshot.business.id == businessID else { return }

        let now = Date()
        let contact = upsertContact(name: name, phone: phone, now: now)
        let lead = createOrReopenLead(for: contact.id, now: now)
        let conversation = createOrFindConversation(contactID: contact.id, leadID: lead.id, now: now)

        appendActivity(
            contactID: contact.id,
            leadID: lead.id,
            appointmentID: nil,
            eventType: .missedCallReceived,
            description: "Missed call received from \(phone).",
            metadata: ["phone": phone],
            now: now
        )

        let autoText = IndustryPreset.render(
            template: snapshot.business.missedCallTemplate,
            businessName: snapshot.business.name
        )
        appendMessage(
            conversationID: conversation.id,
            contactID: contact.id,
            direction: .outbound,
            senderType: .system,
            body: autoText,
            sid: "SM-MOCK-\(UUID().uuidString.prefix(8))",
            now: now,
            unreadDelta: 0
        )

        appendActivity(
            contactID: contact.id,
            leadID: lead.id,
            appointmentID: nil,
            eventType: .autoTextSent,
            description: autoText,
            metadata: [:],
            now: now
        )

        if let incomingReply, !incomingReply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            appendMessage(
                conversationID: conversation.id,
                contactID: contact.id,
                direction: .inbound,
                senderType: .customer,
                body: incomingReply,
                sid: "SM-MOCK-\(UUID().uuidString.prefix(8))",
                now: now.addingTimeInterval(20),
                unreadDelta: 1
            )
            appendActivity(
                contactID: contact.id,
                leadID: lead.id,
                appointmentID: nil,
                eventType: .customerReplied,
                description: incomingReply,
                metadata: [:],
                now: now.addingTimeInterval(20)
            )
        }

        notify()
    }

    func sendOwnerReply(conversationID: UUID, text: String) async throws {
        guard let conversationIndex = snapshot.conversations.firstIndex(where: { $0.id == conversationID }) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let conversation = snapshot.conversations[conversationIndex]
        let now = Date()

        appendMessage(
            conversationID: conversation.id,
            contactID: conversation.contactID,
            direction: .outbound,
            senderType: .owner,
            body: trimmed,
            sid: "SM-MOCK-\(UUID().uuidString.prefix(8))",
            now: now,
            unreadDelta: 0
        )

        if let leadID = conversation.leadID,
           let leadIndex = snapshot.leads.firstIndex(where: { $0.id == leadID }),
           snapshot.leads[leadIndex].status == .new {
            snapshot.leads[leadIndex].status = .contacted
            snapshot.leads[leadIndex].updatedAt = now
            appendActivity(
                contactID: conversation.contactID,
                leadID: leadID,
                appointmentID: nil,
                eventType: .leadStatusChanged,
                description: "Marked Contacted",
                metadata: ["status": LeadStatus.contacted.rawValue],
                now: now
            )
        }

        appendActivity(
            contactID: conversation.contactID,
            leadID: conversation.leadID,
            appointmentID: nil,
            eventType: .ownerReplied,
            description: trimmed,
            metadata: [:],
            now: now
        )

        notify()
    }

    func addInternalNote(contactID: UUID, text: String) async throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let leadID = snapshot.leads.first(where: { $0.contactID == contactID })?.id

        appendActivity(
            contactID: contactID,
            leadID: leadID,
            appointmentID: nil,
            eventType: .noteAdded,
            description: trimmed,
            metadata: [:],
            now: Date()
        )

        notify()
    }

    func updateLeadStatus(leadID: UUID, status: LeadStatus) async throws {
        guard let index = snapshot.leads.firstIndex(where: { $0.id == leadID }) else { return }
        snapshot.leads[index].status = status
        snapshot.leads[index].updatedAt = Date()

        appendActivity(
            contactID: snapshot.leads[index].contactID,
            leadID: leadID,
            appointmentID: nil,
            eventType: .leadStatusChanged,
            description: "Marked \(status.title)",
            metadata: ["status": status.rawValue],
            now: Date()
        )

        notify()
    }

    func bookAppointmentFromLead(
        leadID: UUID,
        serviceOrJob: String,
        assignee: String,
        context: String,
        startTime: Date,
        duration: Int
    ) async throws {
        guard let leadIndex = snapshot.leads.firstIndex(where: { $0.id == leadID }) else { return }
        let lead = snapshot.leads[leadIndex]
        let now = Date()

        let appointment = Appointment(
            id: UUID(),
            businessID: snapshot.business.id,
            contactID: lead.contactID,
            leadID: lead.id,
            serviceOrJob: serviceOrJob,
            assigneeName: assignee,
            contextDetail: context,
            startTime: startTime,
            durationMinutes: duration,
            status: .scheduled,
            twilioCallSID: nil,
            createdAt: now
        )

        snapshot.appointments.append(appointment)
        snapshot.appointments.sort { $0.startTime < $1.startTime }

        snapshot.leads[leadIndex].status = .booked
        snapshot.leads[leadIndex].updatedAt = now

        appendActivity(
            contactID: lead.contactID,
            leadID: lead.id,
            appointmentID: appointment.id,
            eventType: .appointmentBooked,
            description: "\(serviceOrJob) booked for \(startTime.formatted(date: .abbreviated, time: .shortened)).",
            metadata: ["appointment_id": appointment.id.uuidString],
            now: now
        )

        appendActivity(
            contactID: lead.contactID,
            leadID: lead.id,
            appointmentID: appointment.id,
            eventType: .leadStatusChanged,
            description: "Marked Booked",
            metadata: ["status": LeadStatus.booked.rawValue],
            now: now
        )

        notify()
    }

    func triggerConfirmationCall(appointmentID: UUID) async throws {
        guard let index = snapshot.appointments.firstIndex(where: { $0.id == appointmentID }) else { return }
        snapshot.appointments[index].status = .callSent
        snapshot.appointments[index].twilioCallSID = "CA-MOCK-\(UUID().uuidString.prefix(10))"

        let appointment = snapshot.appointments[index]
        appendActivity(
            contactID: appointment.contactID,
            leadID: appointment.leadID,
            appointmentID: appointment.id,
            eventType: .confirmationCallSent,
            description: "Manual confirmation call sent.",
            metadata: ["appointment_status": AppointmentStatus.callSent.rawValue],
            now: Date()
        )

        notify()
    }

    func simulateConfirmationKeypress(appointmentID: UUID, keypress: Int) async throws {
        guard let index = snapshot.appointments.firstIndex(where: { $0.id == appointmentID }) else { return }
        let now = Date()

        switch keypress {
        case 1:
            snapshot.appointments[index].status = .confirmed
            appendActivity(
                contactID: snapshot.appointments[index].contactID,
                leadID: snapshot.appointments[index].leadID,
                appointmentID: appointmentID,
                eventType: .appointmentConfirmed,
                description: "Customer pressed 1 to confirm.",
                metadata: ["keypress": "1"],
                now: now
            )
        case 2:
            snapshot.appointments[index].status = .rescheduleRequested
            appendActivity(
                contactID: snapshot.appointments[index].contactID,
                leadID: snapshot.appointments[index].leadID,
                appointmentID: appointmentID,
                eventType: .leadStatusChanged,
                description: "Customer pressed 2 to request reschedule.",
                metadata: ["keypress": "2"],
                now: now
            )
        case 3:
            snapshot.appointments[index].status = .canceled
            appendActivity(
                contactID: snapshot.appointments[index].contactID,
                leadID: snapshot.appointments[index].leadID,
                appointmentID: appointmentID,
                eventType: .appointmentCanceled,
                description: "Customer pressed 3 to cancel.",
                metadata: ["keypress": "3"],
                now: now
            )
        default:
            return
        }

        notify()
    }

    func switchPreset(_ preset: IndustryPreset) async throws {
        snapshot.business.industryPreset = preset
        snapshot.business.missedCallTemplate = preset.defaultMissedCallTemplate
        snapshot.business.ivrGreetingTemplate = preset.defaultIVRGreetingTemplate
        notify()
    }

    func updateBusinessName(_ name: String) async throws {
        snapshot.business.name = name
        notify()
    }

    func updateMissedCallTemplate(_ template: String) async throws {
        snapshot.business.missedCallTemplate = template
        notify()
    }

    private func appendContinuation(_ continuation: AsyncStream<AssociateSnapshot>.Continuation) {
        continuations.append(continuation)
    }

    private func notify() {
        continuations.forEach { $0.yield(snapshot) }
    }

    @discardableResult
    private func upsertContact(name: String, phone: String, now: Date) -> Contact {
        if let index = snapshot.contacts.firstIndex(where: { $0.phone == phone && $0.businessID == snapshot.business.id }) {
            var existing = snapshot.contacts[index]
            if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                existing.name = name
            }
            snapshot.contacts[index] = existing
            return existing
        }

        let contact = Contact(
            id: UUID(),
            businessID: snapshot.business.id,
            name: name.isEmpty ? "Unknown \(snapshot.business.industryPreset.contactLabel)" : name,
            phone: phone,
            notes: nil,
            createdAt: now
        )
        snapshot.contacts.append(contact)
        return contact
    }

    @discardableResult
    private func createOrReopenLead(for contactID: UUID, now: Date) -> Lead {
        if let index = snapshot.leads.firstIndex(where: { $0.contactID == contactID }) {
            snapshot.leads[index].status = .new
            snapshot.leads[index].updatedAt = now
            return snapshot.leads[index]
        }

        let lead = Lead(
            id: UUID(),
            businessID: snapshot.business.id,
            contactID: contactID,
            status: .new,
            source: "missed_call",
            summary: "Inbound phone lead",
            updatedAt: now,
            createdAt: now
        )
        snapshot.leads.append(lead)
        return lead
    }

    @discardableResult
    private func createOrFindConversation(contactID: UUID, leadID: UUID, now: Date) -> Conversation {
        if let index = snapshot.conversations.firstIndex(where: { $0.contactID == contactID }) {
            snapshot.conversations[index].leadID = leadID
            return snapshot.conversations[index]
        }

        let conversation = Conversation(
            id: UUID(),
            businessID: snapshot.business.id,
            contactID: contactID,
            leadID: leadID,
            lastMessagePreview: nil,
            lastMessageAt: now,
            unreadCount: 0,
            createdAt: now
        )
        snapshot.conversations.append(conversation)
        return conversation
    }

    private func appendMessage(
        conversationID: UUID,
        contactID: UUID,
        direction: MessageDirection,
        senderType: MessageSenderType,
        body: String,
        sid: String?,
        now: Date,
        unreadDelta: Int
    ) {
        let message = Message(
            id: UUID(),
            conversationID: conversationID,
            contactID: contactID,
            direction: direction,
            senderType: senderType,
            body: body,
            twilioMessageSID: sid,
            createdAt: now
        )
        snapshot.messages.append(message)

        if let index = snapshot.conversations.firstIndex(where: { $0.id == conversationID }) {
            snapshot.conversations[index].lastMessagePreview = body
            snapshot.conversations[index].lastMessageAt = now
            snapshot.conversations[index].unreadCount = max(0, snapshot.conversations[index].unreadCount + unreadDelta)
        }
    }

    private func appendActivity(
        contactID: UUID,
        leadID: UUID?,
        appointmentID: UUID?,
        eventType: ActivityEventType,
        description: String,
        metadata: [String: String],
        now: Date
    ) {
        snapshot.activities.append(
            ActivityEvent(
                id: UUID(),
                businessID: snapshot.business.id,
                contactID: contactID,
                leadID: leadID,
                appointmentID: appointmentID,
                eventType: eventType,
                description: description,
                metadata: metadata,
                createdAt: now
            )
        )
    }

    private static func seed(now: Date) -> AssociateSnapshot {
        let businessID = UUID()
        let preset: IndustryPreset = .salon
        let business = Business(
            id: businessID,
            name: "North End Studio",
            industryPreset: preset,
            ownerPhone: "+1 917-555-1100",
            twilioNumber: "+1 917-555-9000",
            missedCallTemplate: preset.defaultMissedCallTemplate,
            ivrGreetingTemplate: preset.defaultIVRGreetingTemplate,
            createdAt: now
        )

        let contactA = Contact(id: UUID(), businessID: businessID, name: "Maya Johnson", phone: "+1 646-555-2001", notes: "Prefers text after 5pm", createdAt: now)
        let contactB = Contact(id: UUID(), businessID: businessID, name: "Jordan Price", phone: "+1 646-555-2002", notes: "Wants weekday mornings", createdAt: now)
        let contactC = Contact(id: UUID(), businessID: businessID, name: "Riley Carter", phone: "+1 646-555-2003", notes: nil, createdAt: now)

        let leadA = Lead(id: UUID(), businessID: businessID, contactID: contactA.id, status: .new, source: "missed_call", summary: "Asked about silk press availability", updatedAt: now, createdAt: now)
        let leadB = Lead(id: UUID(), businessID: businessID, contactID: contactB.id, status: .contacted, source: "missed_call", summary: "Needs braid install quote", updatedAt: now, createdAt: now)
        let leadC = Lead(id: UUID(), businessID: businessID, contactID: contactC.id, status: .booked, source: "missed_call", summary: "Booked color refresh", updatedAt: now, createdAt: now)

        let convoA = Conversation(id: UUID(), businessID: businessID, contactID: contactA.id, leadID: leadA.id, lastMessagePreview: "Do you have tomorrow at 10?", lastMessageAt: now.addingTimeInterval(-900), unreadCount: 1, createdAt: now)
        let convoB = Conversation(id: UUID(), businessID: businessID, contactID: contactB.id, leadID: leadB.id, lastMessagePreview: "Great, thank you!", lastMessageAt: now.addingTimeInterval(-3600), unreadCount: 0, createdAt: now)
        let convoC = Conversation(id: UUID(), businessID: businessID, contactID: contactC.id, leadID: leadC.id, lastMessagePreview: "See you Friday.", lastMessageAt: now.addingTimeInterval(-7200), unreadCount: 0, createdAt: now)

        let messages = [
            Message(id: UUID(), conversationID: convoA.id, contactID: contactA.id, direction: .outbound, senderType: .system, body: IndustryPreset.render(template: preset.defaultMissedCallTemplate, businessName: business.name), twilioMessageSID: "SM-MOCK-1", createdAt: now.addingTimeInterval(-1300)),
            Message(id: UUID(), conversationID: convoA.id, contactID: contactA.id, direction: .inbound, senderType: .customer, body: "Hi, I missed you. Need a silk press this week.", twilioMessageSID: "SM-MOCK-2", createdAt: now.addingTimeInterval(-1000)),
            Message(id: UUID(), conversationID: convoA.id, contactID: contactA.id, direction: .inbound, senderType: .customer, body: "Do you have tomorrow at 10?", twilioMessageSID: "SM-MOCK-3", createdAt: now.addingTimeInterval(-900)),
            Message(id: UUID(), conversationID: convoB.id, contactID: contactB.id, direction: .outbound, senderType: .owner, body: "I can do Thursday at 9:30. Works for you?", twilioMessageSID: "SM-MOCK-4", createdAt: now.addingTimeInterval(-4000)),
            Message(id: UUID(), conversationID: convoB.id, contactID: contactB.id, direction: .inbound, senderType: .customer, body: "Great, thank you!", twilioMessageSID: "SM-MOCK-5", createdAt: now.addingTimeInterval(-3600)),
            Message(id: UUID(), conversationID: convoC.id, contactID: contactC.id, direction: .outbound, senderType: .owner, body: "Booked for Friday 1:00 PM.", twilioMessageSID: "SM-MOCK-6", createdAt: now.addingTimeInterval(-7500)),
            Message(id: UUID(), conversationID: convoC.id, contactID: contactC.id, direction: .inbound, senderType: .customer, body: "See you Friday.", twilioMessageSID: "SM-MOCK-7", createdAt: now.addingTimeInterval(-7200))
        ]

        let appointment = Appointment(
            id: UUID(),
            businessID: businessID,
            contactID: contactC.id,
            leadID: leadC.id,
            serviceOrJob: "Color Refresh",
            assigneeName: "Nadia",
            contextDetail: "Root touch-up + gloss",
            startTime: Calendar.current.date(byAdding: .hour, value: 20, to: now) ?? now,
            durationMinutes: 90,
            status: .scheduled,
            twilioCallSID: nil,
            createdAt: now
        )

        let activities = [
            ActivityEvent(id: UUID(), businessID: businessID, contactID: contactA.id, leadID: leadA.id, appointmentID: nil, eventType: .missedCallReceived, description: "Missed call received from \(contactA.phone).", metadata: [:], createdAt: now.addingTimeInterval(-1400)),
            ActivityEvent(id: UUID(), businessID: businessID, contactID: contactA.id, leadID: leadA.id, appointmentID: nil, eventType: .autoTextSent, description: "Auto-text sent.", metadata: [:], createdAt: now.addingTimeInterval(-1300)),
            ActivityEvent(id: UUID(), businessID: businessID, contactID: contactA.id, leadID: leadA.id, appointmentID: nil, eventType: .customerReplied, description: "Customer replied.", metadata: [:], createdAt: now.addingTimeInterval(-1000)),
            ActivityEvent(id: UUID(), businessID: businessID, contactID: contactB.id, leadID: leadB.id, appointmentID: nil, eventType: .ownerReplied, description: "Owner sent response.", metadata: [:], createdAt: now.addingTimeInterval(-4000)),
            ActivityEvent(id: UUID(), businessID: businessID, contactID: contactC.id, leadID: leadC.id, appointmentID: appointment.id, eventType: .appointmentBooked, description: "Booked Color Refresh", metadata: [:], createdAt: now.addingTimeInterval(-7600)),
            ActivityEvent(id: UUID(), businessID: businessID, contactID: contactC.id, leadID: leadC.id, appointmentID: appointment.id, eventType: .noteAdded, description: "Use low-ammonia color line.", metadata: [:], createdAt: now.addingTimeInterval(-7100))
        ]

        return AssociateSnapshot(
            business: business,
            contacts: [contactA, contactB, contactC],
            leads: [leadA, leadB, leadC],
            conversations: [convoA, convoB, convoC],
            messages: messages,
            appointments: [appointment],
            activities: activities
        )
    }
}
