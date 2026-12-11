import { appendActivity, requireBusinessOwner, sendSms, supabase, textResponse } from "../_shared/drop1.ts";

// Called by the iOS app when the owner replies in a thread.
// Deployed with --no-verify-jwt; the function verifies the owner's session itself.
Deno.serve(async (req) => {
  try {
    if (req.method !== "POST") return textResponse("Method not allowed", 405);

    const body = await req.json().catch(() => ({}));
    const conversationId = String(body.conversation_id ?? "");
    const text = String(body.text ?? "").trim();
    if (!conversationId || !text) return textResponse("Missing conversation_id or text", 400);

    const conversationResult = await supabase
      .from("conversations")
      .select("*")
      .eq("id", conversationId)
      .single();
    if (conversationResult.error) throw conversationResult.error;
    const conversation = conversationResult.data;

    const denied = await requireBusinessOwner(req, conversation.business_id);
    if (denied) return denied;

    const businessResult = await supabase
      .from("businesses")
      .select("*")
      .eq("id", conversation.business_id)
      .single();
    if (businessResult.error) throw businessResult.error;
    const business = businessResult.data;

    const contactResult = await supabase
      .from("contacts")
      .select("*")
      .eq("id", conversation.contact_id)
      .single();
    if (contactResult.error) throw contactResult.error;
    const contact = contactResult.data;

    const sms = await sendSms(contact.phone, text, business.twilio_number);

    const insertMessage = await supabase.from("messages").insert({
      conversation_id: conversation.id,
      contact_id: contact.id,
      direction: "outbound",
      sender_type: "owner",
      body: text,
      twilio_message_sid: sms.sid ?? null,
    });
    if (insertMessage.error) throw insertMessage.error;

    const updateConversation = await supabase
      .from("conversations")
      .update({ last_message_preview: text, last_message_at: new Date().toISOString(), unread_count: 0 })
      .eq("id", conversation.id);
    if (updateConversation.error) throw updateConversation.error;

    if (conversation.lead_id) {
      // Only moves new -> contacted; other statuses are left alone.
      const leadUpdate = await supabase
        .from("leads")
        .update({ status: "contacted", updated_at: new Date().toISOString() })
        .eq("id", conversation.lead_id)
        .eq("status", "new")
        .select("id");
      if (leadUpdate.error) throw leadUpdate.error;

      if ((leadUpdate.data ?? []).length > 0) {
        await appendActivity({
          businessId: business.id,
          contactId: contact.id,
          leadId: conversation.lead_id,
          eventType: "lead_status_changed",
          description: "Marked Contacted",
          metadata: { status: "contacted" },
        });
      }
    }

    await appendActivity({
      businessId: business.id,
      contactId: contact.id,
      leadId: conversation.lead_id,
      eventType: "owner_replied",
      description: text,
      metadata: { twilio_message_sid: sms.sid ?? null },
    });

    return textResponse("ok");
  } catch (error) {
    console.error(error);
    return textResponse("failed", 500);
  }
});
