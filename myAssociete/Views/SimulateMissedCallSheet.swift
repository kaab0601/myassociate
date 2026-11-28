import SwiftUI

struct SimulateMissedCallSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: AssociateStore

    @State private var name = ""
    @State private var phone = "+1 646-555-2999"
    @State private var incomingReply = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Incoming Call") {
                    TextField("Name", text: $name)
                    TextField("Phone", text: $phone)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.phonePad)
                }

                Section("Optional Customer Reply") {
                    TextField("Reply text after auto-text", text: $incomingReply, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .navigationTitle("Simulate Missed Call")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Run") {
                        store.simulateMissedCall(
                            name: name,
                            phone: phone,
                            incomingReply: incomingReply.isEmpty ? nil : incomingReply
                        )
                        dismiss()
                    }
                    .disabled(phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

#Preview {
    SimulateMissedCallSheet(store: AssociateStore())
}
