# myAssociate Copilot Instructions - Drop 1

## Scope Lock (Drop 1 only)
- Build only these product slices:
  1. Missed call -> instant auto-text.
  2. Two-way SMS conversation.
  3. Lead card statuses: `new`, `contacted`, `booked`, `closed`.
  4. Unified contact timeline (`messages + notes + activities + appointments`).
  5. Manual appointment confirmation call trigger.
  6. Industry language presets: `salon` and `home_services`.
- Explicitly out of scope for Drop 1: deposits, payment links, Stripe Connect, VIP payment exemptions, calendar sync, AI auto-replies, review request automations, and scheduled call automation.

## Stack and Architecture
- iOS app: Swift 6 + SwiftUI + Observation (`@Observable`).
- Prefer async/await and structured concurrency.
- Do not introduce `ObservableObject` / `@Published` unless required by a third-party API.
- Organize code in `Models/`, `Services/`, `ViewModels/`, and `Views/`.
- Backend: Supabase (PostgreSQL + Realtime + Edge Functions).
- Core domain object is the contact conversation timeline; optimize UX and code around conversation context first.

## Security Rules
- Never hardcode Twilio credentials, Stripe secrets, or Supabase `service_role` secrets in the iOS app.
- iOS runtime may only expose safe public config (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, and non-secret feature flags).
- Any privileged operation (Twilio voice/SMS send, service-role writes, server webhooks) must execute inside Supabase Edge Functions.

## Config Rules
- Keep local keys in `Config.xcconfig` (gitignored).
- Keep placeholder values in `Config.xcconfig.example`.
- Map only public-safe values into Info.plist build settings.
