import SwiftUI

struct ConfirmationCallSimulatorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: AssociateStore
    let appointmentID: UUID

    private var appointment: Appointment? {
        store.appointments.first(where: { $0.id == appointmentID })
    }

    var body: some View {
        NavigationStack {
            Form {
                if let appointment {
                    Section("Appointment") {
                        Text(store.contact(for: appointment)?.name ?? "Unknown")
                        Text(appointment.serviceOrJob)
                        Text(appointment.startTime.formatted(date: .abbreviated, time: .shortened))
                        Text("Status: \(appointment.status.title)")
                            .foregroundStyle(appointment.status.color)
                    }
                }

                Section("Keypress Simulator") {
                    Button("Press 1 - Confirm") {
                        store.simulateConfirmationKeypress(appointmentID: appointmentID, keypress: 1)
                    }
                    Button("Press 2 - Reschedule Request") {
                        store.simulateConfirmationKeypress(appointmentID: appointmentID, keypress: 2)
                    }
                    Button("Press 3 - Cancel", role: .destructive) {
                        store.simulateConfirmationKeypress(appointmentID: appointmentID, keypress: 3)
                    }
                }
            }
            .navigationTitle("Call Simulator")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    if let appointment = AssociateStore().appointments.first {
        ConfirmationCallSimulatorSheet(store: AssociateStore(), appointmentID: appointment.id)
    }
}
