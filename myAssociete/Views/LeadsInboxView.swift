import SwiftUI

struct LeadsInboxView: View {
    @Bindable var store: AssociateStore

    @State private var selectedFilter: LeadFilter = .all
    @State private var isShowingSimulateSheet = false

    var body: some View {
        NavigationStack {
            List(filteredConversations) { conversation in
                NavigationLink {
                    ConversationDetailView(store: store, conversationID: conversation.id)
                        .onAppear { store.markConversationRead(conversation.id) }
                } label: {
                    LeadRow(
                        conversation: conversation,
                        contact: store.contact(for: conversation),
                        lead: store.lead(for: conversation)
                    )
                }
            }
            .navigationTitle("Leads")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 8) {
                        ForEach(LeadFilter.allCases) { filter in
                            Button(filter.title) { selectedFilter = filter }
                                .buttonStyle(.bordered)
                                .tint(selectedFilter == filter ? .blue : .secondary)
                                .controlSize(.small)
                        }
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    if !store.isLiveMode {
                        Button("Simulate Missed Call") {
                            isShowingSimulateSheet = true
                        }
                    }
                }
            }
            .sheet(isPresented: $isShowingSimulateSheet) {
                SimulateMissedCallSheet(store: store)
            }
            .overlay {
                if filteredConversations.isEmpty {
                    ContentUnavailableView("No leads", systemImage: "tray")
                }
            }
        }
    }

    private var filteredConversations: [Conversation] {
        switch selectedFilter {
        case .all:
            return store.sortedConversations
        default:
            return store.sortedConversations.filter { store.lead(for: $0)?.status == selectedFilter.status }
        }
    }
}

private enum LeadFilter: String, CaseIterable, Identifiable {
    case all
    case new
    case contacted
    case booked
    case closed

    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var status: LeadStatus? {
        switch self {
        case .all: nil
        case .new: .new
        case .contacted: .contacted
        case .booked: .booked
        case .closed: .closed
        }
    }
}

private struct LeadRow: View {
    let conversation: Conversation
    let contact: Contact?
    let lead: Lead?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(contact?.name ?? "Unknown")
                    .font(.headline)
                Spacer()
                if let lead {
                    Text(lead.status.title)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(lead.status.color.opacity(0.2), in: Capsule())
                }
            }

            Text(contact?.phone ?? "")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let preview = conversation.lastMessagePreview {
                Text(preview)
                    .font(.subheadline)
                    .lineLimit(2)
            }

            HStack {
                if conversation.unreadCount > 0 {
                    Text("\(conversation.unreadCount) unread")
                        .font(.caption2.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.blue.opacity(0.15), in: Capsule())
                }

                Spacer()

                Text((conversation.lastMessageAt ?? conversation.createdAt).formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    LeadsInboxView(store: AssociateStore())
}
