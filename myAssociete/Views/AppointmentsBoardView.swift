import SwiftUI

struct AppointmentsBoardView: View {
    @Bindable var store: AssociateStore

    @State private var selectedAppointment: Appointment?

    var body: some View {
        NavigationStack {
            List {
                Section("Today") {
                    appointmentRows(store.todayAppointments)
                }

                Section("Tomorrow") {
                    appointmentRows(store.tomorrowAppointments)
                }
            }
            .navigationTitle("Appointments")
            .sheet(item: $selectedAppointment) { appointment in
                ConfirmationCallSimulatorSheet(store: store, appointmentID: appointment.id)
            }
        }
    }

    @ViewBuilder
    private func appointmentRows(_ items: [Appointment]) -> some View {
        if items.isEmpty {
            Text("No appointments")
                .foregroundStyle(.secondary)
        } else {
            ForEach(items) { appointment in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(store.contact(for: appointment)?.name ?? "Unknown")
                            .font(.headline)
                        Spacer()
                        Text(appointment.status.title)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(appointment.status.color.opacity(0.2), in: Capsule())
                    }

                    Text("\(store.preset.serviceLabel): \(appointment.serviceOrJob)")
                    Text("\(store.preset.assigneeLabel): \(appointment.assigneeName)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if !appointment.contextDetail.isEmpty {
                        Text("\(store.preset.contextLabel): \(appointment.contextDetail)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text("\(appointment.startTime.formatted(date: .abbreviated, time: .shortened)) • \(appointment.durationMinutes) min")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack {
                        Button("Call to Confirm") {
                            store.triggerConfirmationCall(appointmentID: appointment.id)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(appointment.status == .canceled || appointment.status == .confirmed)

                        Button("Open Simulator") {
                            selectedAppointment = appointment
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

#Preview {
    AppointmentsBoardView(store: AssociateStore())
}
