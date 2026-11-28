//
//  myAssocieteTests.swift
//  myAssocieteTests
//
//  Created by Aboubacar Kanadji on 11/21/26.
//

import Foundation
import Testing
@testable import myAssociete

struct myAssocieteTests {

    @Test("IndustryPreset labels switch by domain")
    func industryPresetLabels() {
        #expect(IndustryPreset.salon.contactLabel == "Client")
        #expect(IndustryPreset.salon.serviceLabel == "Service")
        #expect(IndustryPreset.homeServices.contactLabel == "Customer")
        #expect(IndustryPreset.homeServices.serviceLabel == "Job")
    }

    @Test("Mock repository can create missed-call lead flow")
    func mockMissedCallFlow() async throws {
        let repository = MockAssociateRepository()
        let initial = try await repository.fetchSnapshot()

        try await repository.simulateMissedCall(
            businessID: initial.business.id,
            name: "Test Caller",
            phone: "+1 646-555-8888",
            incomingReply: "Need help today"
        )

        let updated = try await repository.fetchSnapshot()
        #expect(updated.contacts.contains(where: { $0.phone == "+1 646-555-8888" }))
        #expect(updated.leads.contains(where: { $0.status == .new }))
        #expect(updated.messages.contains(where: { $0.senderType == .system }))
        #expect(updated.activities.contains(where: { $0.eventType == .missedCallReceived }))
    }

    @MainActor
    @Test("Store actions drive booking + confirmation statuses")
    func storeBooksAndConfirmsAppointment() async throws {
        let repository = MockAssociateRepository()
        let store = AssociateStore(repository: repository)

        await eventually {
            !store.leads.isEmpty
        }

        guard let lead = store.leads.first else {
            Issue.record("Expected seeded lead")
            return
        }

        store.bookAppointmentFromLead(
            leadID: lead.id,
            serviceOrJob: "Demo Service",
            assignee: "Demo Assignee",
            context: "Demo Context",
            startTime: Date().addingTimeInterval(7200),
            duration: 60
        )

        await eventually {
            store.appointments.contains(where: { $0.serviceOrJob == "Demo Service" })
        }

        guard let appointment = store.appointments.first(where: { $0.serviceOrJob == "Demo Service" }) else {
            Issue.record("Expected newly booked appointment")
            return
        }

        store.triggerConfirmationCall(appointmentID: appointment.id)
        await eventually {
            store.appointments.contains(where: { $0.id == appointment.id && $0.status == .callSent })
        }

        store.simulateConfirmationKeypress(appointmentID: appointment.id, keypress: 1)
        await eventually {
            store.appointments.contains(where: { $0.id == appointment.id && $0.status == .confirmed })
        }
    }

    @MainActor
    private func eventually(
        timeoutNanoseconds: UInt64 = 1_500_000_000,
        intervalNanoseconds: UInt64 = 50_000_000,
        condition: @escaping () -> Bool
    ) async {
        let start = DispatchTime.now().uptimeNanoseconds
        while DispatchTime.now().uptimeNanoseconds - start < timeoutNanoseconds {
            if condition() { return }
            try? await Task.sleep(nanoseconds: intervalNanoseconds)
        }
        #expect(condition())
    }
}
