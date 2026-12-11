import {
  ActivityEventType,
  appendActivity,
  EDGE_BASE_URL,
  escapeXml,
  isTwilioForm,
  renderTemplate,
  requireBusinessOwner,
  supabase,
  textResponse,
  TWILIO_ACCOUNT_SID,
  twilioAuthHeader,
  twiml,
} from "../_shared/drop1.ts";

const MENU = "Press 1 to confirm. Press 2 to request a reschedule. Press 3 to cancel.";

function callbackUrl(appointmentId: string): string {
  return `${EDGE_BASE_URL}/twilio-confirmation-call?appointment_id=${encodeURIComponent(appointmentId)}`;
}

async function loadAppointment(appointmentId: string) {
  const result = await supabase.from("appointments").select("*").eq("id", appointmentId).single();
  if (result.error) throw result.error;
  return result.data;
}

async function loadBusiness(businessId: string) {
  const result = await supabase.from("businesses").select("*").eq("id", businessId).single();
  if (result.error) throw result.error;
  return result.data;
}

function gatherTwiml(appointmentId: string, greeting: string): Response {
  const action = escapeXml(callbackUrl(appointmentId));
  const spoken = escapeXml(`${greeting} ${MENU}`.trim());
  return twiml(
    `<Gather numDigits="1" action="${action}" method="POST" timeout="6">` +
      `<Say voice="alice">${spoken}</Say></Gather>` +
      `<Say voice="alice">We did not receive a selection. Goodbye.</Say>`,
  );
}

// Returns false when the digit is not 1, 2 or 3.
async function applyKeypress(appointmentId: string, digit: string): Promise<boolean> {
  const outcomes: Record<string, { status: string; eventType: ActivityEventType; description: string }> = {
    "1": { status: "confirmed", eventType: "appointment_confirmed", description: "Customer pressed 1 to confirm." },
    // The Drop 1 event list has no reschedule event; lead_status_changed is the closest fit.
    "2": {
      status: "reschedule_requested",
      eventType: "lead_status_changed",
      description: "Customer pressed 2 to request a reschedule.",
    },
    "3": { status: "canceled", eventType: "appointment_canceled", description: "Customer pressed 3 to cancel." },
  };
  const outcome = outcomes[digit];
  if (!outcome) return false;

  const appointment = await loadAppointment(appointmentId);
  const update = await supabase.from("appointments").update({ status: outcome.status }).eq("id", appointmentId);
  if (update.error) throw update.error;

  await appendActivity({
    businessId: appointment.business_id,
    contactId: appointment.contact_id,
    leadId: appointment.lead_id,
    appointmentId: appointment.id,
    eventType: outcome.eventType,
    description: outcome.description,
    metadata: { keypress: digit, appointment_status: outcome.status },
  });
  return true;
}

async function startCall(appointmentId: string): Promise<string> {
  const appointment = await loadAppointment(appointmentId);
  const business = await loadBusiness(appointment.business_id);

  const contactResult = await supabase
    .from("contacts")
    .select("phone")
    .eq("id", appointment.contact_id)
    .single();
  if (contactResult.error) throw contactResult.error;

  const response = await fetch(
    `https://api.twilio.com/2010-04-01/Accounts/${TWILIO_ACCOUNT_SID}/Calls.json`,
    {
      method: "POST",
      headers: {
        Authorization: twilioAuthHeader(),
        "Content-Type": "application/x-www-form-urlencoded",
      },
      body: new URLSearchParams({
        To: contactResult.data.phone,
        From: business.twilio_number,
        Url: callbackUrl(appointmentId),
        Method: "POST",
      }),
    },
  );
  if (!response.ok) throw new Error(`Twilio call failed: ${await response.text()}`);
  const call = await response.json();

  const update = await supabase
    .from("appointments")
    .update({ status: "call_sent", twilio_call_sid: call.sid ?? null })
    .eq("id", appointmentId);
  if (update.error) throw update.error;

  await appendActivity({
    businessId: appointment.business_id,
    contactId: appointment.contact_id,
    leadId: appointment.lead_id,
    appointmentId: appointment.id,
    eventType: "confirmation_call_sent",
    description: "Confirmation call placed.",
    metadata: { twilio_call_sid: call.sid ?? null },
  });

  return call.sid ?? "";
}

Deno.serve(async (req) => {
  const fromTwilio = isTwilioForm(req);
  try {
    const queryAppointmentId = new URL(req.url).searchParams.get("appointment_id") ?? "";

    // Twilio: first request plays the menu, the Gather callback carries Digits.
    if (fromTwilio) {
      const form = await req.formData();
      const digits = String(form.get("Digits") ?? "");
      if (!queryAppointmentId) return twiml(`<Say voice="alice">Sorry, something went wrong.</Say>`);

      const appointment = await loadAppointment(queryAppointmentId);
      const business = await loadBusiness(appointment.business_id);
      const greeting = renderTemplate(business.ivr_greeting_template, business.name);

      if (!digits) return gatherTwiml(queryAppointmentId, greeting);
      if (!(await applyKeypress(queryAppointmentId, digits))) {
        return gatherTwiml(queryAppointmentId, "Sorry, that was not a valid option.");
      }
      return twiml(`<Say voice="alice">Thank you. Goodbye.</Say>`);
    }

    // App: owner taps "Call to Confirm" (or simulates a keypress). Requires the owner's session.
    const body = await req.json().catch(() => ({}));
    const appointmentId = String(body.appointment_id ?? queryAppointmentId);
    if (!appointmentId) return textResponse("Missing appointment_id", 400);

    const appointment = await loadAppointment(appointmentId);
    const denied = await requireBusinessOwner(req, appointment.business_id);
    if (denied) return denied;

    const digits = String(body.Digits ?? "");
    if (digits) {
      if (!(await applyKeypress(appointmentId, digits))) return textResponse("Invalid keypress", 400);
      return textResponse("keypress_applied");
    }

    const sid = await startCall(appointmentId);
    return textResponse(`call_started:${sid}`);
  } catch (error) {
    console.error(error);
    if (fromTwilio) return twiml(`<Say voice="alice">Sorry, something went wrong.</Say>`);
    return textResponse("failed", 500);
  }
});
