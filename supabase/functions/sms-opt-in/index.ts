import {
  appendActivity,
  findOrCreateContact,
  findOrCreateConversation,
  sendSms,
  supabase,
  TWILIO_FROM_NUMBER,
} from "../_shared/drop1.ts";

// Public endpoint behind the "Text me" form on the website. Records the
// visitor's SMS consent, creates a lead, and sends the opt-in confirmation.
// Deployed with --no-verify-jwt because the website has no sign-in.

const ALLOWED_ORIGIN = Deno.env.get("OPT_IN_ALLOWED_ORIGIN") ?? "https://kaab0601.github.io";

const OPT_IN_MESSAGE =
  "myAssociate: You're opted in to receive SMS messages about your service request, booking, and appointment updates. " +
  "Message frequency varies. Message/data rates may apply. Reply HELP for help, STOP to opt out.";

const corsHeaders = {
  "Access-Control-Allow-Origin": ALLOWED_ORIGIN,
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "content-type",
  "Vary": "Origin",
};

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

// US numbers only: returns E.164 (+1XXXXXXXXXX) or null.
function normalizeUsPhone(raw: string): string | null {
  const digits = raw.replace(/\D/g, "");
  const ten = digits.length === 11 && digits.startsWith("1") ? digits.slice(1) : digits;
  if (ten.length !== 10 || !/^[2-9]\d{2}[2-9]\d{6}$/.test(ten)) return null;
  return `+1${ten}`;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: corsHeaders });
  if (req.method !== "POST") return json({ ok: false, error: "Method not allowed" }, 405);

  try {
    const body = await req.json().catch(() => ({}));

    // Honeypot: real visitors never fill this hidden field.
    if (String(body.website ?? "").trim() !== "") return json({ ok: true });

    // Consent is optional: without it we only record a callback request
    // and never send a text.
    const consent = body.consent === true;
    const kind = consent ? "sms_web_opt_in" : "web_callback_request";
    const phone = normalizeUsPhone(String(body.phone ?? ""));
    if (!phone) {
      return json({ ok: false, error: "Please enter a valid 10-digit US mobile number." }, 400);
    }
    const name = String(body.name ?? "").trim().slice(0, 80);

    const businessResult = await supabase
      .from("businesses")
      .select("*")
      .eq("twilio_number", TWILIO_FROM_NUMBER)
      .limit(1)
      .maybeSingle();
    if (businessResult.error) throw businessResult.error;
    const business = businessResult.data;
    if (!business) throw new Error("No business matches TWILIO_FROM_NUMBER");
    if (phone === business.twilio_number) {
      return json({ ok: false, error: "Please enter your own mobile number." }, 400);
    }

    const contact = await findOrCreateContact(business.id, phone, name || "Website visitor");

    // At most one confirmation text per number per 24 hours.
    const since = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
    const recent = await supabase
      .from("activities")
      .select("id")
      .eq("contact_id", contact.id)
      .eq("event_type", "note_added")
      .eq("metadata->>kind", kind)
      .gte("created_at", since)
      .limit(1);
    if (recent.error) throw recent.error;
    if ((recent.data ?? []).length > 0) return json({ ok: true });

    const leadLookup = await supabase
      .from("leads")
      .select("*")
      .eq("business_id", business.id)
      .eq("contact_id", contact.id)
      .order("created_at", { ascending: false })
      .limit(1)
      .maybeSingle();
    if (leadLookup.error) throw leadLookup.error;

    const leadResult = leadLookup.data
      ? await supabase
        .from("leads")
        .update({
          status: leadLookup.data.status === "closed" ? "new" : leadLookup.data.status,
          updated_at: new Date().toISOString(),
        })
        .eq("id", leadLookup.data.id)
        .select("*")
        .single()
      : await supabase
        .from("leads")
        .insert({ business_id: business.id, contact_id: contact.id, status: "new", source: "web_form" })
        .select("*")
        .single();
    if (leadResult.error) throw leadResult.error;
    const lead = leadResult.data;

    const conversation = await findOrCreateConversation(business.id, contact.id, lead.id);

    // The consent record: who agreed, when, and from where.
    await appendActivity({
      businessId: business.id,
      contactId: contact.id,
      leadId: lead.id,
      eventType: "note_added",
      description: consent
        ? "Opted in to text messages on the website form"
        : "Requested a callback on the website form (no text consent)",
      metadata: {
        kind,
        consent,
        phone,
        page: String(body.page ?? "").slice(0, 300),
        user_agent: (req.headers.get("user-agent") ?? "").slice(0, 300),
      },
    });

    if (!consent) return json({ ok: true, texted: false });

    // The consent is saved even if the confirmation text cannot be sent.
    try {
      const sms = await sendSms(phone, OPT_IN_MESSAGE, business.twilio_number);
      const messageInsert = await supabase.from("messages").insert({
        conversation_id: conversation.id,
        contact_id: contact.id,
        direction: "outbound",
        sender_type: "system",
        body: OPT_IN_MESSAGE,
        twilio_message_sid: sms.sid ?? null,
      });
      if (messageInsert.error) throw messageInsert.error;
      const conversationUpdate = await supabase
        .from("conversations")
        .update({ last_message_preview: OPT_IN_MESSAGE, last_message_at: new Date().toISOString() })
        .eq("id", conversation.id);
      if (conversationUpdate.error) throw conversationUpdate.error;
      await appendActivity({
        businessId: business.id,
        contactId: contact.id,
        leadId: lead.id,
        eventType: "auto_text_sent",
        description: "Opt-in confirmation text sent",
        metadata: { twilio_message_sid: sms.sid ?? null },
      });
    } catch (smsError) {
      console.error("opt-in confirmation text failed", smsError);
    }

    return json({ ok: true });
  } catch (error) {
    console.error(error);
    return json({ ok: false, error: "Something went wrong. Please call or text us instead." }, 500);
  }
});
