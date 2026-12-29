// Sends 24 h and 1 h appointment reminders. Called every 5 minutes by
// pg_cron (see migrations/20261229000003_appointment_reminders.sql) with the
// shared secret in the x-reminders-secret header.
//
// Secrets (Supabase dashboard > Edge Functions > Secrets, never in git):
//   REMINDERS_SECRET     the same value as the Vault secret "reminders_secret"
//   FCM_SERVICE_ACCOUNT  Firebase service-account JSON (push; optional)
//   RESEND_API_KEY       Resend key for the email fallback (optional)
//   REMINDER_EMAIL_FROM  e.g. "Sukjai Clinic <reminders@your-domain>"
import { sendPush, serviceAccount } from "../_shared/fcm.ts";
import { remove, rpc } from "../_shared/supa.ts";

type Due = {
  appointment_id: string;
  kind: "24h" | "1h";
  start_time: string;
  patient_id: string;
  full_name: string;
  email: string | null;
  language: "th" | "en";
  doctor_th: string;
  doctor_en: string;
  clinic_name: string;
  clinic_phone: string;
  email_fallback: boolean;
  tokens: string[];
};

function when(iso: string, lang: string): string {
  return new Intl.DateTimeFormat(lang === "th" ? "th-TH" : "en-GB", {
    timeZone: "Asia/Bangkok",
    weekday: "short",
    day: "numeric",
    month: "short",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  }).format(new Date(iso));
}

export function message(r: Due): { title: string; body: string } {
  const t = when(r.start_time, r.language);
  if (r.language === "th") {
    return {
      title: r.kind === "1h" ? "อีก 1 ชั่วโมงถึงเวลานัดหมอ" : "พรุ่งนี้มีนัดหมอ",
      body: `${r.doctor_th} · ${t} · ${r.clinic_name}`,
    };
  }
  return {
    title: r.kind === "1h" ? "Doctor visit in 1 hour" : "Doctor visit tomorrow",
    body: `${r.doctor_en} · ${t} · ${r.clinic_name}`,
  };
}

async function sendEmail(r: Due, m: { title: string; body: string }): Promise<boolean> {
  const key = Deno.env.get("RESEND_API_KEY");
  const from = Deno.env.get("REMINDER_EMAIL_FROM");
  if (!key || !from || !r.email) return false;
  const note = r.language === "th"
    ? `หากต้องการเปลี่ยนนัด กรุณาเปิดแอป EggBuddy หรือโทร ${r.clinic_phone}`
    : `To change it, open EggBuddy or call ${r.clinic_phone}.`;
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({ from, to: [r.email], subject: m.title, text: `${m.body}\n\n${note}` }),
  });
  if (!res.ok) console.error(`Email failed: ${res.status}`);
  return res.ok;
}

Deno.serve(async (req) => {
  const secret = Deno.env.get("REMINDERS_SECRET");
  if (!secret || req.headers.get("x-reminders-secret") !== secret) {
    return new Response(JSON.stringify({ error: "NOT_ALLOWED" }), { status: 401 });
  }
  let data: Due[];
  try {
    data = await rpc("claim_due_reminders");
  } catch (e) {
    console.error("claim_due_reminders failed", (e as Error).message);
    return new Response(JSON.stringify({ error: "DB" }), { status: 500 });
  }
  const sa = serviceAccount();
  const result = { due: 0, push: 0, email: 0, none: 0 };
  for (const r of data ?? []) {
    result.due++;
    const m = message(r);
    let pushed = false;
    if (sa) {
      for (const token of r.tokens) {
        const res = await sendPush(sa, token, m.title, m.body, {
          appointment_id: r.appointment_id,
          kind: `reminder_${r.kind}`,
        });
        if (res === "sent") pushed = true;
        if (res === "bad_token") await remove(`device_tokens?token=eq.${encodeURIComponent(token)}`);
      }
    }
    if (pushed) result.push++;
    else if (r.email_fallback && await sendEmail(r, m)) result.email++;
    else result.none++; // still shown in the app (notifications table)
  }
  return new Response(JSON.stringify(result), { headers: { "Content-Type": "application/json" } });
});
