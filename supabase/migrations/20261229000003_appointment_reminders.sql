-- Reminders 24 h and 1 h before each active booking.
-- Every 5 minutes pg_cron calls the send-reminders Edge Function, which
-- claims the due reminders here (each one exactly once) and sends a push
-- notification, or an email if push isn't possible.

create extension if not exists pg_net;
create extension if not exists pg_cron;

-- Marks due reminders as sent and returns what to send. Rows are claimed
-- before sending, so a reminder is never sent twice, even if two runs
-- overlap. Cancelled and moved bookings are never reminded. Bookings made
-- shortly before the visit skip the reminder they'd get straight away.
create or replace function public.claim_due_reminders(p_now timestamptz default now())
returns table (
  appointment_id uuid, kind text, start_time timestamptz,
  patient_id uuid, full_name text, email text, language text,
  doctor_th text, doctor_en text, clinic_name text, clinic_phone text,
  email_fallback boolean, tokens text[])
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare s public.clinic_settings := public.settings();
begin
  return query
  with due as (
    select a.id,
           case when a.start_time <= p_now + interval '1 hour' then '1h' else '24h' end as k
    from public.appointments a
    where a.status = 'booked' and a.patient_id is not null and a.start_time > p_now
      and (
        (s.reminder_1h and a.reminder_1h_sent_at is null
          and a.start_time <= p_now + interval '1 hour'
          and a.created_at < a.start_time - interval '1 hour')
        or
        (s.reminder_24h and a.reminder_24h_sent_at is null
          and a.start_time <= p_now + interval '24 hours' and a.start_time > p_now + interval '1 hour'
          and a.created_at < a.start_time - interval '24 hours')
      )
    for update of a skip locked
  ), claimed as (
    update public.appointments a
       set reminder_1h_sent_at = case when due.k = '1h' then p_now else a.reminder_1h_sent_at end,
           -- a 1 h reminder also closes the 24 h one, so it can't come late
           reminder_24h_sent_at = coalesce(a.reminder_24h_sent_at, p_now)
      from due where a.id = due.id
    returning a.id, due.k, a.start_time, a.patient_id, a.doctor_id
  ), noted as (
    insert into public.notifications (user_id, appointment_id, kind, data)
    select c.patient_id, c.id, 'reminder_' || c.k, jsonb_build_object('start_time', c.start_time)
    from claimed c
    returning appointment_id
  )
  select c.id, c.k, c.start_time, c.patient_id, p.full_name, p.email, p.language,
         d.name_th, d.name_en, s.clinic_name, s.clinic_phone, s.email_fallback,
         coalesce((select array_agg(t.token) from public.device_tokens t where t.user_id = c.patient_id), '{}')
  from claimed c
  join public.profiles p on p.id = c.patient_id
  join public.doctors d on d.id = c.doctor_id;
end $$;

revoke execute on function public.claim_due_reminders(timestamptz) from anon, authenticated, public;
grant execute on function public.claim_due_reminders(timestamptz) to service_role;

-- Called by pg_cron. The function URL and shared secret live in Vault
-- (see docs/appointments/TESTING.md); without them nothing is sent.
create or replace function public.call_send_reminders()
returns void language plpgsql security definer set search_path = public as $$
declare base text; secret text;
begin
  select decrypted_secret into base from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into secret from vault.decrypted_secrets where name = 'reminders_secret';
  if base is null or secret is null then return; end if;
  perform net.http_post(
    url := rtrim(base, '/') || '/functions/v1/send-reminders',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-reminders-secret', secret),
    body := '{}'::jsonb,
    timeout_milliseconds := 20000);
end $$;
revoke execute on function public.call_send_reminders() from anon, authenticated, public;

select cron.schedule('appointment-reminders', '*/5 * * * *', 'select public.call_send_reminders()');

-- Patients may remove their own push tokens (sign out on a device).
create index if not exists device_tokens_user on public.device_tokens (user_id);
