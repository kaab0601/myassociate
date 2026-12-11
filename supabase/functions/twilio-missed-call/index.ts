import {
  appendActivity,
  escapeXml,
  findOrCreateContact,
  findOrCreateConversation,
  isTwilioForm,
  renderTemplate,
  requireBusinessOwner,
  sanitizePhone,
  sendSms,
  supabase,
  textResponse,
  twiml,
} from "../_shared/drop1.ts";

// Twilio Voice webhook for a call the owner did not answer (forward unanswered
// calls to the Twilio number). Also accepts JSON from the app for testing.
Deno.serve(async (req) => {
  const fromTwilio = isTwilioForm(req);
  try {
    const url = new URL(req.url);
    const payload: Record<string, string> = {};
    if (fromTwilio) {
      for (const [key, value] of (await req.formData()).entries()) payload[key] = String(value);
    } else {
      const body = await req.json().catch(() => ({}));
      for (const [key, value] of Object.entries(body)) payload[key] = String(value ?? "");
      // The JSON path is for the signed-in owner only; never let the public text arbitrary numbers.
      const denied = await requireBusinessOwner(req, payload.business_id ?? url.searchParams.get("business_id") ?? "");
      if (denied) return denied;
    }

    const from = sanitizePhone(payload.From ?? "");
    const to = sanitizePhone(payload.To ?? "");
    const businessId = payload.business_id ?? url.searchParams.get("business_id") ?? "";
    if (!from) return textResponse("Missing From", 400);

    const businessQuery = supabase.from("businesses").select("*");
    const businessResult = businessId
      ? await businessQuery.eq("id", businessId).single()
      : await businessQuery.eq("twilio_number", to).limit(1).single();
    if (businessResult.error) throw businessResult.error;
    const business = businessResult.data;

    const contact = await findOrCreateContact(business.id, from, payload.CallerName);

    // Create a lead, or reopen the latest one if it was closed.
    const leadLookup = await supabase
      .from("leads")
      .select("*")
      .eq("business_id", business.id)
      .eq("contact_id", contact.id)
      .order("created_at", { ascending: false })
      .limit(1)
      .maybeSingle();
    if (leadLookup.error) throw leadLookup.error;

    const nowIso = new Date().toISOString();
    const leadResult = leadLookup.data
      ? await supabase
        .from("leads")
        .update({
          status: leadLookup.data.status === "closed" ? "new" : leadLookup.data.status,
          updated_at: nowIso,
        })
        .eq("id", leadLookup.data.id)
        .select("*")
        .single()
      : await supabase
        .from("leads")
        .insert({ business_id: business.id, contact_id: contact.id, status: "new", source: "missed_call" })
        .select("*")
        .single();
    if (leadResult.error) throw leadResult.error;
    const lead = leadResult.data;

    const conversation = await findOrCreateConversation(business.id, contact.id, lead.id);

    await appendActivity({
      businessId: business.id,
      contactId: contact.id,
      leadId: lead.id,
      eventType: "missed_call_received",
      description: `Missed call received from ${from}`,
      metadata: { from, call_sid: payload.CallSid ?? null },
    });

    const smsBody = renderTemplate(business.missed_call_template, business.name);
    const sms = await sendSms(from, smsBody, business.twilio_number);

    const messageInsert = await supabase.from("messages").insert({
      conversation_id: conversation.id,
      contact_id: contact.id,
      direction: "outbound",
      sender_type: "system",
      body: smsBody,
      twilio_message_sid: sms.sid ?? null,
    });
    if (messageInsert.error) throw messageInsert.error;

    const conversationUpdate = await supabase
      .from("conversations")
      .update({ last_message_preview: smsBody, last_message_at: new Date().toISOString() })
      .eq("id", conversation.id);
    if (conversationUpdate.error) throw conversationUpdate.error;

    await appendActivity({
      businessId: business.id,
      contactId: contact.id,
      leadId: lead.id,
      eventType: "auto_text_sent",
      description: "Auto-text sent",
      metadata: { twilio_message_sid: sms.sid ?? null },
    });

    if (fromTwilio) {
      const spoken = escapeXml(`Sorry we missed your call. ${business.name} just sent you a text message.`);
      return twiml(`<Say voice="alice">${spoken}</Say><Hangup/>`);
    }
    return textResponse("ok");
  } catch (error) {
    console.error(error);
    if (fromTwilio) {
      return twiml(`<Say voice="alice">Sorry, we could not take your call right now.</Say><Hangup/>`);
    }
    const message = error instanceof Error ? error.message : String(error);
    return textResponse(`failed: ${message}`, 500);
  }
});
