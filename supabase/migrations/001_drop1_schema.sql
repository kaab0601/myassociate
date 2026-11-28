-- myAssociate Drop 1 schema

create extension if not exists pgcrypto;

create table if not exists businesses (
    id uuid primary key default gen_random_uuid(),
    name text not null,
    industry_preset text not null check (industry_preset in ('salon', 'home_services')),
    owner_phone text not null,
    twilio_number text not null,
    missed_call_template text not null,
    ivr_greeting_template text not null,
    created_at timestamptz not null default now()
);

create table if not exists contacts (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null references businesses(id) on delete cascade,
    name text not null,
    phone text not null,
    notes text,
    created_at timestamptz not null default now(),
    unique (business_id, phone)
);

create table if not exists leads (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null references businesses(id) on delete cascade,
    contact_id uuid not null references contacts(id) on delete cascade,
    status text not null default 'new' check (status in ('new', 'contacted', 'booked', 'closed')),
    source text not null default 'missed_call',
    summary text,
    updated_at timestamptz not null default now(),
    created_at timestamptz not null default now()
);

create table if not exists conversations (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null references businesses(id) on delete cascade,
    contact_id uuid not null references contacts(id) on delete cascade,
    lead_id uuid references leads(id) on delete set null,
    last_message_preview text,
    last_message_at timestamptz,
    unread_count integer not null default 0,
    created_at timestamptz not null default now()
);

create table if not exists messages (
    id uuid primary key default gen_random_uuid(),
    conversation_id uuid not null references conversations(id) on delete cascade,
    contact_id uuid not null references contacts(id) on delete cascade,
    direction text not null check (direction in ('inbound', 'outbound')),
    sender_type text not null check (sender_type in ('customer', 'owner', 'system')),
    body text not null,
    twilio_message_sid text,
    created_at timestamptz not null default now()
);

create table if not exists appointments (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null references businesses(id) on delete cascade,
    contact_id uuid not null references contacts(id) on delete cascade,
    lead_id uuid references leads(id) on delete set null,
    service_or_job text not null,
    assignee_name text,
    context_detail text,
    start_time timestamptz not null,
    duration_minutes integer not null,
    status text not null default 'scheduled' check (status in ('scheduled', 'call_sent', 'confirmed', 'reschedule_requested', 'canceled')),
    twilio_call_sid text,
    created_at timestamptz not null default now()
);

create table if not exists activities (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null references businesses(id) on delete cascade,
    contact_id uuid not null references contacts(id) on delete cascade,
    lead_id uuid references leads(id) on delete set null,
    appointment_id uuid references appointments(id) on delete set null,
    event_type text not null check (
        event_type in (
            'missed_call_received',
            'auto_text_sent',
            'customer_replied',
            'owner_replied',
            'lead_status_changed',
            'appointment_booked',
            'confirmation_call_sent',
            'appointment_confirmed',
            'appointment_canceled',
            'note_added'
        )
    ),
    description text not null,
    metadata jsonb not null default '{}'::jsonb,
    created_at timestamptz not null default now()
);

alter publication supabase_realtime add table leads;
alter publication supabase_realtime add table conversations;
alter publication supabase_realtime add table messages;
alter publication supabase_realtime add table appointments;
alter publication supabase_realtime add table activities;
