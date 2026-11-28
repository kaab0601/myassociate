import SwiftUI

struct ConversationDetailView: View {
    @Bindable var store: AssociateStore
    let conversationID: UUID

    @State private var composerText = ""
    @State private var isShowingBookSheet = false

    private var conversation: Conversation? {
        store.conversations.first(where: { $0.id == conversationID })
    }

    private var lead: Lead? {
        guard let conversation else { return nil }
        return store.lead(for: conversation)
    }

    private var contact: Contact? {
        guard let conversation else { return nil }
        return store.contact(for: conversation)
    }

    private var timeline: [TimelineItem] {
        store.timeline(for: conversationID)
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header
                Divider()

                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(timeline) { item in
                            switch item {
                            case let .message(message):
                                MessageBubble(message: message)
                                    .id(message.id)
                            case let .activity(activity):
                                ActivityPill(activity: activity)
                                    .id(activity.id)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }

                Divider()
                composer
            }
            .navigationTitle(contact?.name ?? "Conversation")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $isShowingBookSheet) {
                if let lead {
                    BookAppointmentSheet(store: store, lead: lead)
                }
            }
            .onChange(of: timeline.count) {
                if let last = timeline.last {
                    withAnimation {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Status", selection: Binding(
                    get: { lead?.status ?? .new },
                    set: { newStatus in
                        if let lead {
                            store.updateLeadStatus(leadID: lead.id, status: newStatus)
                        }
                    }
                )) {
                    ForEach(LeadStatus.allCases) { status in
                        Text(status.title).tag(status)
                    }
                }
                .pickerStyle(.segmented)

                Button("Book \(store.preset.serviceLabel)") {
                    isShowingBookSheet = true
                }
                .buttonStyle(.borderedProminent)
                .disabled(lead == nil)
            }

            if let phone = contact?.phone {
                Text(phone)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
    }

    private var composer: some View {
        VStack(spacing: 8) {
            TextField("Message or note", text: $composerText, axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.roundedBorder)

            HStack {
                Button("Add Note") {
                    guard let contact else { return }
                    store.addInternalNote(contactID: contact.id, text: composerText)
                    composerText = ""
                }
                .buttonStyle(.bordered)
                .disabled(composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || contact == nil)

                Spacer()

                Button("Send SMS") {
                    store.sendOwnerReply(conversationID: conversationID, text: composerText)
                    composerText = ""
                }
                .buttonStyle(.borderedProminent)
                .disabled(composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding()
        .background(.background)
    }
}

private struct MessageBubble: View {
    let message: Message

    private var alignment: HorizontalAlignment {
        switch message.senderType {
        case .customer: .leading
        case .owner, .system: .trailing
        }
    }

    private var tint: Color {
        switch message.senderType {
        case .customer: .gray.opacity(0.18)
        case .owner: .blue.opacity(0.2)
        case .system: .green.opacity(0.18)
        }
    }

    var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(message.body)
                .padding(10)
                .background(tint, in: RoundedRectangle(cornerRadius: 12))

            Text(message.createdAt.formatted(date: .omitted, time: .shortened))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: message.senderType == .customer ? .leading : .trailing)
    }
}

private struct ActivityPill: View {
    let activity: ActivityEvent

    var body: some View {
        HStack {
            Spacer()
            VStack(spacing: 2) {
                Text(activity.eventType.timelineLabel)
                    .font(.caption.weight(.semibold))
                Text(activity.description)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.secondary.opacity(0.12), in: Capsule())
            Spacer()
        }
    }
}

#Preview {
    NavigationStack {
        if let conversation = AssociateStore().sortedConversations.first {
            ConversationDetailView(store: AssociateStore(), conversationID: conversation.id)
        }
    }
}
