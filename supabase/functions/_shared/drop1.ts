import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are injected by Supabase at runtime.
export const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
export const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
export const TWILIO_ACCOUNT_SID = Deno.env.get("TWILIO_ACCOUNT_SID")!;
export const TWILIO_AUTH_TOKEN = Deno.env.get("TWILIO_AUTH_TOKEN")!;
export const TWILIO_FROM_NUMBER = Deno.env.get("TWILIO_FROM_NUMBER") ?? "";

// Public base URL Twilio uses to call back into these functions.
export const EDGE_BASE_URL = (Deno.env.get("EDGE_BASE_URL") ?? `${SUPABASE_URL}/functions/v1`)
  .replace(/\/+$/, "");

export const supabase = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY);

export type ActivityEventType =
  | "missed_call_received"
  | "auto_text_sent"
  | "customer_replied"
  | "owner_replied"
  | "lead_status_changed"
  | "appointment_booked"
  | "confirmation_call_sent"
  | "appointment_confirmed"
  | "appointment_canceled"
  | "note_added";

export function twilioAuthHeader(): string {
  return `Basic ${btoa(`${TWILIO_ACCOUNT_SID}:${TWILIO_AUTH_TOKEN}`)}`;
}

export function sanitizePhone(value: string): string {
  return value.trim();
}

export function escapeXml(value: string): string {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&apos;");
}

export function renderTemplate(template: string, businessName: string): string {
  return template.replaceAll("[Business]", businessName.trim() || "us");
}

export function xmlResponse(body: string): Response {
  return new Response(body, { headers: { "Content-Type": "application/xml" } });
}

export function twiml(inner = ""): Response {
  return xmlResponse(`<?xml version="1.0" encoding="UTF-8"?><Response>${inner}</Response>`);
}

export function textResponse(body: string, status = 200): Response {
  return new Response(body, { status, headers: { "Content-Type": "text/plain; charset=utf-8" } });
}

export function isTwilioForm(req: Request): boolean {
  return (req.headers.get("content-type") ?? "").includes("application/x-www-form-urlencoded");
}

export async function sendSms(to: string, body: string, from?: string): Promise<{ sid?: string }> {
  const sender = (from ?? "").trim() || TWILIO_FROM_NUMBER;
  if (!sender) {
    throw new Error("No sender number: set businesses.twilio_number or TWILIO_FROM_NUMBER");
  }

  const response = await fetch(
    `https://api.twilio.com/2010-04-01/Accounts/${TWILIO_ACCOUNT_SID}/Messages.json`,
    {
      method: "POST",
      headers: {
        Authorization: twilioAuthHeader(),
        "Content-Type": "application/x-www-form-urlencoded",
      },
      body: new URLSearchParams({ To: sanitizePhone(to), From: sender, Body: body }),
    },
  );

  if (!response.ok) {
    throw new Error(`Twilio SMS failed: ${await response.text()}`);
  }
  return await response.json();
}

// Looks up a contact by (business_id, phone). Never overwrites an existing name.
export async function findOrCreateContact(businessId: string, phone: string, name?: string) {
  const existing = await supabase
    .from("contacts")
    .select("*")
    .eq("business_id", businessId)
    .eq("phone", phone)
    .maybeSingle();
  if (existing.error) throw existing.error;
  if (existing.data) return existing.data;

  const created = await supabase
    .from("contacts")
    .insert({ business_id: businessId, phone, name: (name ?? "").trim() || "Unknown caller" })
    .select("*")
    .single();
  if (created.error) throw created.error;
  return created.data;
}

export async function findOrCreateConversation(businessId: string, contactId: string, leadId: string | null) {
  const existing = await supabase
    .from("conversations")
    .select("*")
    .eq("business_id", businessId)
    .eq("contact_id", contactId)
    .order("created_at", { ascending: true })
    .limit(1)
    .maybeSingle();
  if (existing.error) throw existing.error;

  if (existing.data) {
    if (leadId && existing.data.lead_id !== leadId) {
      const updated = await supabase
        .from("conversations")
        .update({ lead_id: leadId })
        .eq("id", existing.data.id)
        .select("*")
        .single();
      if (updated.error) throw updated.error;
      return updated.data;
    }
    return existing.data;
  }

  const created = await supabase
    .from("conversations")
    .insert({ business_id: businessId, contact_id: contactId, lead_id: leadId })
    .select("*")
    .single();
  if (created.error) throw created.error;
  return created.data;
}

export async function appendActivity(input: {
  businessId: string;
  contactId: string;
  leadId?: string | null;
  appointmentId?: string | null;
  eventType: ActivityEventType;
  description: string;
  metadata?: Record<string, unknown>;
}): Promise<void> {
  const { error } = await supabase.from("activities").insert({
    business_id: input.businessId,
    contact_id: input.contactId,
    lead_id: input.leadId ?? null,
    appointment_id: input.appointmentId ?? null,
    event_type: input.eventType,
    description: input.description,
    metadata: input.metadata ?? {},
  });
  if (error) throw error;
}

// Verifies the caller's Supabase access token and that they own the business.
// Returns null when allowed, otherwise the error Response to send back.
export async function requireBusinessOwner(req: Request, businessId: string): Promise<Response | null> {
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "").trim();
  if (!token) return textResponse("Sign in required", 401);

  const { data, error } = await supabase.auth.getUser(token);
  if (error || !data.user) return textResponse("Invalid session", 401);

  const business = await supabase
    .from("businesses")
    .select("id")
    .eq("id", businessId)
    .eq("owner_user_id", data.user.id)
    .maybeSingle();
  if (business.error) throw business.error;
  if (!business.data) return textResponse("Not allowed", 403);
  return null;
}
