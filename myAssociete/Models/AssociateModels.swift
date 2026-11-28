import Foundation
import SwiftUI

struct Business: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var name: String
    var industryPreset: IndustryPreset
    var ownerPhone: String
    var twilioNumber: String
    var missedCallTemplate: String
    var ivrGreetingTemplate: String
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case industryPreset = "industry_preset"
        case ownerPhone = "owner_phone"
        case twilioNumber = "twilio_number"
        case missedCallTemplate = "missed_call_template"
        case ivrGreetingTemplate = "ivr_greeting_template"
        case createdAt = "created_at"
    }
}

struct Contact: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var businessID: UUID
    var name: String
    var phone: String
    var notes: String?
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case businessID = "business_id"
        case name
        case phone
        case notes
        case createdAt = "created_at"
    }
}

enum LeadStatus: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case new
    case contacted
    case booked
    case closed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .new: "New"
        case .contacted: "Contacted"
        case .booked: "Booked"
        case .closed: "Closed"
        }
    }

    var color: Color {
        switch self {
        case .new: .blue
        case .contacted: .orange
        case .booked: .green
        case .closed: .secondary
        }
    }
}

struct Lead: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var businessID: UUID
    var contactID: UUID
    var status: LeadStatus
    var source: String
    var summary: String?
    var updatedAt: Date
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case businessID = "business_id"
        case contactID = "contact_id"
        case status
        case source
        case summary
        case updatedAt = "updated_at"
        case createdAt = "created_at"
    }
}

struct Conversation: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var businessID: UUID
    var contactID: UUID
    var leadID: UUID?
    var lastMessagePreview: String?
    var lastMessageAt: Date?
    var unreadCount: Int
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case businessID = "business_id"
        case contactID = "contact_id"
        case leadID = "lead_id"
        case lastMessagePreview = "last_message_preview"
        case lastMessageAt = "last_message_at"
        case unreadCount = "unread_count"
        case createdAt = "created_at"
    }
}

enum MessageDirection: String, Codable, Hashable, Sendable {
    case inbound
    case outbound
}

enum MessageSenderType: String, Codable, Hashable, Sendable {
    case customer
    case owner
    case system
}

struct Message: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var conversationID: UUID
    var contactID: UUID
    var direction: MessageDirection
    var senderType: MessageSenderType
    var body: String
    var twilioMessageSID: String?
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case conversationID = "conversation_id"
        case contactID = "contact_id"
        case direction
        case senderType = "sender_type"
        case body
        case twilioMessageSID = "twilio_message_sid"
        case createdAt = "created_at"
    }
}

enum AppointmentStatus: String, CaseIterable, Codable, Hashable, Sendable {
    case scheduled
    case callSent = "call_sent"
    case confirmed
    case rescheduleRequested = "reschedule_requested"
    case canceled

    var title: String {
        switch self {
        case .scheduled: "Scheduled"
        case .callSent: "Call Sent"
        case .confirmed: "Confirmed"
        case .rescheduleRequested: "Reschedule Requested"
        case .canceled: "Canceled"
        }
    }

    var color: Color {
        switch self {
        case .scheduled: .blue
        case .callSent: .orange
        case .confirmed: .green
        case .rescheduleRequested: .purple
        case .canceled: .red
        }
    }
}

struct Appointment: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var businessID: UUID
    var contactID: UUID
    var leadID: UUID?
    var serviceOrJob: String
    var assigneeName: String
    var contextDetail: String
    var startTime: Date
    var durationMinutes: Int
    var status: AppointmentStatus
    var twilioCallSID: String?
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case businessID = "business_id"
        case contactID = "contact_id"
        case leadID = "lead_id"
        case serviceOrJob = "service_or_job"
        case assigneeName = "assignee_name"
        case contextDetail = "context_detail"
        case startTime = "start_time"
        case durationMinutes = "duration_minutes"
        case status
        case twilioCallSID = "twilio_call_sid"
        case createdAt = "created_at"
    }
}

enum ActivityEventType: String, CaseIterable, Codable, Hashable, Sendable {
    case missedCallReceived = "missed_call_received"
    case autoTextSent = "auto_text_sent"
    case customerReplied = "customer_replied"
    case ownerReplied = "owner_replied"
    case leadStatusChanged = "lead_status_changed"
    case appointmentBooked = "appointment_booked"
    case confirmationCallSent = "confirmation_call_sent"
    case appointmentConfirmed = "appointment_confirmed"
    case appointmentCanceled = "appointment_canceled"
    case noteAdded = "note_added"

    var timelineLabel: String {
        switch self {
        case .missedCallReceived: "Missed call received"
        case .autoTextSent: "Auto-text sent"
        case .customerReplied: "Customer replied"
        case .ownerReplied: "Owner replied"
        case .leadStatusChanged: "Lead status changed"
        case .appointmentBooked: "Appointment booked"
        case .confirmationCallSent: "Confirmation call sent"
        case .appointmentConfirmed: "Appointment confirmed"
        case .appointmentCanceled: "Appointment canceled"
        case .noteAdded: "Internal note added"
        }
    }
}

struct ActivityEvent: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var businessID: UUID
    var contactID: UUID
    var leadID: UUID?
    var appointmentID: UUID?
    var eventType: ActivityEventType
    var description: String
    var metadata: [String: String]
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case businessID = "business_id"
        case contactID = "contact_id"
        case leadID = "lead_id"
        case appointmentID = "appointment_id"
        case eventType = "event_type"
        case description
        case metadata
        case createdAt = "created_at"
    }
}

struct AssociateSnapshot: Codable, Hashable, Sendable {
    var business: Business
    var contacts: [Contact]
    var leads: [Lead]
    var conversations: [Conversation]
    var messages: [Message]
    var appointments: [Appointment]
    var activities: [ActivityEvent]
}

enum TimelineItem: Identifiable, Hashable, Sendable {
    case message(Message)
    case activity(ActivityEvent)

    var id: UUID {
        switch self {
        case let .message(message): message.id
        case let .activity(activity): activity.id
        }
    }

    var createdAt: Date {
        switch self {
        case let .message(message): message.createdAt
        case let .activity(activity): activity.createdAt
        }
    }
}
