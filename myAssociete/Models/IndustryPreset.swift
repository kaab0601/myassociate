import Foundation

/// Language preset for the business. Drop 1 ships exactly two: Salon and Home Services.
/// Raw values match the `businesses.industry_preset` check constraint.
enum IndustryPreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case salon
    case homeServices = "home_services"

    var id: String { rawValue }

    /// Placeholder replaced with the business name when a template is rendered.
    static let businessPlaceholder = "[Business]"

    var title: String {
        switch self {
        case .salon: "Salon"
        case .homeServices: "Home Services"
        }
    }

    var contactLabel: String {
        switch self {
        case .salon: "Client"
        case .homeServices: "Customer"
        }
    }

    var serviceLabel: String {
        switch self {
        case .salon: "Service"
        case .homeServices: "Job"
        }
    }

    var assigneeLabel: String {
        switch self {
        case .salon: "Stylist"
        case .homeServices: "Technician"
        }
    }

    var contextLabel: String {
        switch self {
        case .salon: "Notes"
        case .homeServices: "Service Address"
        }
    }

    var defaultMissedCallTemplate: String {
        switch self {
        case .salon:
            "Thanks for calling [Business]. I'm with a client right now — reply here with what you need and I'll text you right back."
        case .homeServices:
            "Thanks for calling [Business]. I'm on a job right now — reply here with what you need and I'll get right back to you."
        }
    }

    /// Spoken at the start of the manual confirmation call, before the Press 1 / 2 / 3 menu.
    var defaultIVRGreetingTemplate: String {
        "Hi, this is [Business] calling to confirm your upcoming appointment."
    }

    /// Replaces `[Business]` in a template with the business name.
    static func render(template: String, businessName: String) -> String {
        let name = businessName.trimmingCharacters(in: .whitespacesAndNewlines)
        return template.replacingOccurrences(
            of: businessPlaceholder,
            with: name.isEmpty ? "us" : name
        )
    }
}
