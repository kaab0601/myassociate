-- Drop 1: owner sign-in + row-level security.
-- Keeps the 7-table schema: the owner is a column on businesses, not a new table.
-- Edge Functions use service_role, which bypasses RLS, so the Twilio webhooks are unaffected.

alter table businesses
    add column if not exists owner_user_id uuid references auth.users (id) on delete set null;

create index if not exists businesses_owner_user_id_idx on businesses (owner_user_id);

-- True when the signed-in user owns the given business.
-- SECURITY DEFINER so policies on businesses/other tables cannot recurse into RLS.
create or replace function public.owns_business(target_business_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
        select 1
        from public.businesses b
        where b.id = target_business_id
          and b.owner_user_id = auth.uid()
    );
$$;

revoke all on function public.owns_business(uuid) from public, anon;
grant execute on function public.owns_business(uuid) to authenticated;

alter table businesses enable row level security;
alter table contacts enable row level security;
alter table leads enable row level security;
alter table conversations enable row level security;
alter table messages enable row level security;
alter table appointments enable row level security;
alter table activities enable row level security;

-- Start from a clean slate: anon gets nothing, authenticated gets only what the app needs.
revoke all on businesses, contacts, leads, conversations, messages, appointments, activities from anon;
revoke all on businesses, contacts, leads, conversations, messages, appointments, activities from authenticated;

grant select on businesses, contacts, leads, conversations, messages, appointments, activities to authenticated;
grant insert on appointments, activities to authenticated;
grant update on leads, appointments to authenticated;
-- Owners may edit only these business columns (never owner_user_id or twilio_number).
grant update (name, industry_preset, missed_call_template, ivr_greeting_template) on businesses to authenticated;

drop policy if exists businesses_select_own on businesses;
create policy businesses_select_own on businesses
    for select to authenticated using (owner_user_id = auth.uid());

drop policy if exists businesses_update_own on businesses;
create policy businesses_update_own on businesses
    for update to authenticated
    using (owner_user_id = auth.uid())
    with check (owner_user_id = auth.uid());

drop policy if exists contacts_select_own on contacts;
create policy contacts_select_own on contacts
    for select to authenticated using (public.owns_business(business_id));

drop policy if exists leads_select_own on leads;
create policy leads_select_own on leads
    for select to authenticated using (public.owns_business(business_id));

drop policy if exists leads_update_own on leads;
create policy leads_update_own on leads
    for update to authenticated
    using (public.owns_business(business_id))
    with check (public.owns_business(business_id));

drop policy if exists conversations_select_own on conversations;
create policy conversations_select_own on conversations
    for select to authenticated using (public.owns_business(business_id));

drop policy if exists messages_select_own on messages;
create policy messages_select_own on messages
    for select to authenticated
    using (
        exists (
            select 1
            from public.conversations c
            where c.id = messages.conversation_id
              and public.owns_business(c.business_id)
        )
    );

drop policy if exists appointments_select_own on appointments;
create policy appointments_select_own on appointments
    for select to authenticated using (public.owns_business(business_id));

drop policy if exists appointments_insert_own on appointments;
create policy appointments_insert_own on appointments
    for insert to authenticated with check (public.owns_business(business_id));

drop policy if exists appointments_update_own on appointments;
create policy appointments_update_own on appointments
    for update to authenticated
    using (public.owns_business(business_id))
    with check (public.owns_business(business_id));

drop policy if exists activities_select_own on activities;
create policy activities_select_own on activities
    for select to authenticated using (public.owns_business(business_id));

drop policy if exists activities_insert_own on activities;
create policy activities_insert_own on activities
    for insert to authenticated with check (public.owns_business(business_id));
