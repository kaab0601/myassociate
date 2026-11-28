-- Drop 1 bootstrap seed for a single business.
-- Run this AFTER `supabase/migrations/001_drop1_schema.sql`.

-- 1) Update values below.
-- 2) Run this in Supabase SQL editor.
-- 3) Copy the returned `id` into Config.xcconfig as BUSINESS_ID.

insert into businesses (
    name,
    industry_preset,
    owner_phone,
    twilio_number,
    missed_call_template,
    ivr_greeting_template
) values (
    'Your Business Name',
    'salon', -- or 'home_services'
    '+15555550100',
    '+15555550123',
    'Thanks for calling [Business]. I''m with a client right now - reply here with what you need and I''ll text you right back.',
    'Hi, this is [Business] calling to confirm your upcoming appointment.'
)
returning id, name, industry_preset, twilio_number, created_at;
