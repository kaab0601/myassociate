import SwiftUI

struct SettingsView: View {
    @Bindable var store: AssociateStore

    var body: some View {
        NavigationStack {
            Form {
                Section("Environment") {
                    HStack {
                        Circle()
                            .fill(store.isLiveMode ? .green : .orange)
                            .frame(width: 10, height: 10)
                        Text(store.modeBannerText)
                            .font(.subheadline.weight(.semibold))
                    }
                }

                Section("Industry Preset") {
                    Picker("Preset", selection: Binding(
                        get: { store.business.industryPreset },
                        set: { store.switchPreset($0) }
                    )) {
                        ForEach(IndustryPreset.allCases) { preset in
                            Text(preset.title).tag(preset)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Business") {
                    TextField("Business Name", text: Binding(
                        get: { store.business.name },
                        set: { store.updateBusinessName($0) }
                    ))
                }

                Section("Missed-Call Auto-Text") {
                    TextEditor(text: Binding(
                        get: { store.business.missedCallTemplate },
                        set: { store.updateMissedCallTemplate($0) }
                    ))
                    .frame(minHeight: 100)

                    Text("Live preview")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(
                        IndustryPreset.render(
                            template: store.business.missedCallTemplate,
                            businessName: store.business.name
                        )
                    )
                    .font(.callout)
                }

                Section("Live Diagnostics") {
                    LabeledContent("Mode") {
                        Text(store.isLiveMode ? "Live Supabase" : "Mock")
                    }

                    LabeledContent("BUSINESS_ID") {
                        Text(store.configuredBusinessID)
                            .font(.caption)
                            .textSelection(.enabled)
                    }

                    Label(
                        store.hasValidConfiguredBusinessID ? "Valid BUSINESS_ID format" : "Invalid or missing BUSINESS_ID",
                        systemImage: store.hasValidConfiguredBusinessID ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(store.hasValidConfiguredBusinessID ? .green : .orange)

                    if let errorMessage = store.errorMessage, !errorMessage.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Last Error")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .textSelection(.enabled)
                        }
                    }
                }

                if store.isLiveMode {
                    Section {
                        Button("Sign Out", role: .destructive) {
                            Task { await store.signOut() }
                        }
                    }
                }
            }
            .navigationTitle("Settings")
        }
    }
}

#Preview {
    SettingsView(store: AssociateStore())
}
