import SwiftUI

struct BookAppointmentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: AssociateStore
    let lead: Lead

    @State private var serviceOrJob = ""
    @State private var assignee = ""
    @State private var contextDetail = ""
    @State private var startTime = Date().addingTimeInterval(3600)
    @State private var duration = 60

    var body: some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField(store.preset.serviceLabel, text: $serviceOrJob)
                    TextField(store.preset.assigneeLabel, text: $assignee)
                    TextField(store.preset.contextLabel, text: $contextDetail)
                    DatePicker("Start", selection: $startTime)
                    Stepper("Duration: \(duration) min", value: $duration, in: 15...360, step: 15)
                }
            }
            .navigationTitle("Book \(store.preset.serviceLabel)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Book") {
                        store.bookAppointmentFromLead(
                            leadID: lead.id,
                            serviceOrJob: serviceOrJob,
                            assignee: assignee,
                            context: contextDetail,
                            startTime: startTime,
                            duration: duration
                        )
                        dismiss()
                    }
                    .disabled(serviceOrJob.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if serviceOrJob.isEmpty {
                    serviceOrJob = store.preset == .salon ? "Silk Press" : "AC Tune-up"
                }
                if assignee.isEmpty {
                    assignee = store.preset == .salon ? "Nadia" : "Tech A"
                }
            }
        }
    }
}
