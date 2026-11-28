# myAssociate - Drop 1

SwiftUI Drop 1 for owner-operated service businesses.

## Structure

- `myAssociete/Models/`
  - `IndustryPreset.swift`
  - `AssociateModels.swift`
- `myAssociete/Services/`
  - `AssociateRepository.swift`
  - `MockAssociateRepository.swift`
  - `SupabaseAssociateRepository.swift`
- `myAssociete/ViewModels/`
  - `AssociateStore.swift`
- `myAssociete/Views/`
  - `LeadsInboxView.swift`
  - `ConversationDetailView.swift`
  - `BookAppointmentSheet.swift`
  - `AppointmentsBoardView.swift`
  - `ConfirmationCallSimulatorSheet.swift`
  - `SimulateMissedCallSheet.swift`
  - `SettingsView.swift`
- `supabase/migrations/`
  - `001_drop1_schema.sql`
- `supabase/functions/`
  - `twilio-missed-call/index.ts`
  - `twilio-inbound-sms/index.ts`
  - `twilio-send-sms/index.ts`
  - `twilio-confirmation-call/index.ts`

## Features

- Missed call -> instant auto-text
- Two-way SMS conversations
- Lead inbox with statuses (`new`, `contacted`, `booked`, `closed`)
- Unified contact timeline (messages, activities, and notes)
- Manual confirmation call trigger + IVR keypress simulator
- Salon/Home Services preset-driven terminology

## Run

Open `myAssociete.xcodeproj` in Xcode and run the `myAssociete` scheme on an iOS simulator.

## Config

1. Copy `Config.xcconfig.example` to `Config.xcconfig`.
2. Add your values for `SUPABASE_URL` and `SUPABASE_ANON_KEY`.
3. In Xcode, assign `Config.xcconfig` as Base Configuration for the app target Debug/Release configurations.

`Config.xcconfig` is gitignored and should never include Twilio or Supabase service-role secrets.

## Notes

- Project language mode is Swift 6 (`SWIFT_VERSION = 6.0`).
- iOS app reads only Supabase public config from Info.plist (`SUPABASE_URL`, `SUPABASE_ANON_KEY`).
- Twilio secret operations run in Supabase Edge Functions.
