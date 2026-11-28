# Drop 1 - Live Twilio Bring-Up

1. Run `supabase/migrations/001_drop1_schema.sql` in Supabase SQL Editor.
2. Insert one business row in `businesses` with your real Twilio number in E.164 (for example `+14155550123`) and choose `industry_preset` (`salon` or `home_services`).
   - Use `supabase/seeds/001_drop1_business_seed.sql` to create the row and copy the returned `id`.
3. Add local iOS config:
   - Copy `Config.xcconfig.example` to `Config.xcconfig`.
   - Set `SUPABASE_URL` and `SUPABASE_ANON_KEY`.
   - Optionally define `BUSINESS_ID` in target build settings so the app opens your production business.
4. Set Edge Function secrets in Supabase:
   - `SUPABASE_URL`
   - `SUPABASE_SERVICE_ROLE_KEY`
   - `TWILIO_ACCOUNT_SID`
   - `TWILIO_AUTH_TOKEN`
   - `TWILIO_FROM_NUMBER`
   - `EDGE_BASE_URL` (for example `https://<project-ref>.functions.supabase.co`)
   - Reference values from `supabase/functions/.env.example`.
5. Deploy Drop 1 functions:
   - `supabase/functions/twilio-missed-call`
   - `supabase/functions/twilio-inbound-sms`
   - `supabase/functions/twilio-send-sms`
   - `supabase/functions/twilio-confirmation-call`
6. Configure Twilio webhooks on your number:
   - Voice webhook -> `POST https://<project-ref>.functions.supabase.co/twilio-missed-call?business_id=<BUSINESS_ID>`
   - Messaging webhook -> `POST https://<project-ref>.functions.supabase.co/twilio-inbound-sms`
7. First live missed-call test:
   - Call the Twilio number from a real phone.
   - Verify auto-text arrives instantly.
   - Reply by SMS from the same phone.
   - Confirm in app: lead appears in `Leads`, unread count increments, timeline shows `Missed call received`, `Auto-text sent`, and `Customer replied`.
