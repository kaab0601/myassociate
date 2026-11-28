import {
  appendActivity,
  findOrCreateContact,
  findOrCreateConversation,
  sanitizePhone,
  supabase,
  textResponse,
  twiml,
} from "../_shared/drop1.ts";

// Twilio Messaging webhook. Always answers with empty TwiML: a plain-text body
// would be sent back to the customer as an SMS.
Deno.serve(async (req) => {
  try {
    const form = await req.formData();
    const from = sanitizePhone(String(form.get("From") ?? ""));
    const to = sanitizePhone(String(form.get("To") ?? ""));
    const body = String(form.get("Body") ?? "").trim();
    const sid = String(form.get("MessageSid") ?? "");
    if (!from || !to || !body) return textResponse("Missing required params", 400);

    const businessResult = await supabase
      .from("businesses")
      .select("*")
      .eq("twilio_number", to)
      .limit(1)
      .single();
    if (businessResult.error) throw businessResult.error;
    const business = businessResult.data;

    const contact = await findOrCreateContact(business.id, from);

    const leadLookup = await supabase
      .from("leads")
      .select("*")
      .eq("business_id", business.id)
      .eq("contact_id", contact.id)
      .order("created_at", { ascending: false })
      .limit(1)
      .maybeSingle();
    if (leadLookup.error) throw leadLookup.error;

    // Someone who texts without calling first still gets a lead card.
    let lead = leadLookup.data;
    if (!lead) {
      const created = await supabase
        .from("leads")
        .insert({ business_id: business.id, contact_id: contact.id, status: "new", source: "inbound_sms" })
        .select("*")
        .single();
      if (created.error) throw created.error;
      lead = created.data;
    }

    const conversation = await findOrCreateConversation(business.id, contact.id, lead.id);

    const insertMessage = await supabase.from("messages").insert({
      conversation_id: conversation.id,
      contact_id: contact.id,
      direction: "inbound",
      sender_type: "customer",
      body,
      twilio_message_sid: sid || null,
    });
    if (insertMessage.error) throw insertMessage.error;

    const updateConversation = await supabase
      .from("conversations")
      .update({
        last_message_preview: body,
        last_message_at: new Date().toISOString(),
        unread_count: (conversation.unread_count ?? 0) + 1,
      })
      .eq("id", conversation.id);
    if (updateConversation.error) throw updateConversation.error;

    await appendActivity({
      businessId: business.id,
      contactId: contact.id,
      leadId: lead.id,
      eventType: "customer_replied",
      description: body,
      metadata: { twilio_message_sid: sid || null },
    });

    return twiml();
  } catch (error) {
    console.error(error);
    return twiml();
  }
});
