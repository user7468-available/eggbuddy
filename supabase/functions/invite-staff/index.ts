// Admin invites a doctor (or another admin) by email. Creates the clinic
// login if needed, gives it the role, links the doctor record and emails a
// sign-in code. Only signed-in clinic admins may call it.
import { createUser, rpc, select, sendSignInCode, userFromJwt } from "../_shared/supa.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function reply(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    // Who is calling? Only clinic admins.
    const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
    const caller = await userFromJwt(jwt);
    if (!caller) return reply({ error: "NOT_SIGNED_IN" }, 401);
    const [me] = await select(`profiles?id=eq.${caller.id}&select=role`);
    if (me?.role !== "admin") return reply({ error: "NOT_ALLOWED" }, 403);

    const { email, role, doctor_id, full_name } = await req.json().catch(() => ({}));
    const clean = String(email ?? "").trim().toLowerCase();
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(clean)) return reply({ error: "BAD_EMAIL" }, 400);
    if (role !== "doctor" && role !== "admin") return reply({ error: "BAD_STATUS" }, 400);

    // Create the login (marked as a staff invite so no patient consent is
    // needed), or reuse an existing one with this email.
    await fetch(`${Deno.env.get("SUPABASE_URL")!.replace(/\/$/, "")}/rest/v1/staff_invites`, {
      method: "POST",
      headers: {
        apikey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
        Authorization: `Bearer ${Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!}`,
        "Content-Type": "application/json",
        Prefer: "resolution=merge-duplicates",
      },
      body: JSON.stringify({ email: clean }),
    });
    const created = await createUser({
      email: clean,
      email_confirm: true,
      app_metadata: { staff: true },
      user_metadata: { full_name: String(full_name ?? "").slice(0, 120) },
    });
    const userId = created?.id ?? (await select(`profiles?email=eq.${encodeURIComponent(clean)}&select=id`))[0]?.id;
    if (!userId) return reply({ error: "UNKNOWN" }, 500);

    await rpc("link_staff", { p_profile: userId, p_role: role, p_doctor: doctor_id ?? null });

    // Email a sign-in code ("Clinic staff sign in" > Email code).
    await sendSignInCode(clean);
    return reply({ ok: true, user_id: userId });
  } catch (e) {
    console.error("invite-staff failed", (e as Error).message);
    return reply({ error: "UNKNOWN" }, 500);
  }
});
