// Tiny Supabase REST helper for Edge Functions (no npm download needed).
const url = () => Deno.env.get("SUPABASE_URL")!.replace(/\/$/, "");
const serviceKey = () => Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

function headers(key = serviceKey(), extra: Record<string, string> = {}) {
  return { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json", ...extra };
}

async function json(res: Response) {
  const text = await res.text();
  const body = text ? JSON.parse(text) : null;
  if (!res.ok) throw Object.assign(new Error(body?.message ?? body?.msg ?? res.statusText), { status: res.status, body });
  return body;
}

/** Calls a database function with the service role. */
export const rpc = (name: string, args: Record<string, unknown> = {}) =>
  fetch(`${url()}/rest/v1/rpc/${name}`, { method: "POST", headers: headers(), body: JSON.stringify(args) }).then(json);

/** GET /rest/v1/<path> with the service role. */
export const select = (path: string) => fetch(`${url()}/rest/v1/${path}`, { headers: headers() }).then(json);

export const remove = (path: string) =>
  fetch(`${url()}/rest/v1/${path}`, { method: "DELETE", headers: headers() }).then(json);

/** The user behind a login token, or null. */
export async function userFromJwt(jwt: string): Promise<{ id: string } | null> {
  const res = await fetch(`${url()}/auth/v1/user`, {
    headers: { apikey: Deno.env.get("SUPABASE_ANON_KEY")!, Authorization: `Bearer ${jwt}` },
  });
  return res.ok ? await res.json() : null;
}

/** Creates a login (admin API). Returns null if the email is taken. */
export async function createUser(body: Record<string, unknown>): Promise<{ id: string } | null> {
  const res = await fetch(`${url()}/auth/v1/admin/users`, { method: "POST", headers: headers(), body: JSON.stringify(body) });
  if (res.status === 422) return null;
  return await json(res);
}

/** Emails a sign-in code to an existing login. */
export const sendSignInCode = (email: string) =>
  fetch(`${url()}/auth/v1/otp`, {
    method: "POST",
    headers: headers(Deno.env.get("SUPABASE_ANON_KEY")!),
    body: JSON.stringify({ email, create_user: false }),
  });
