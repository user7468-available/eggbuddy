-- Reminder tests: each reminder once, never for cancelled bookings.
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/reminders_test.sql
\set ON_ERROR_STOP 1
begin;

create function pg_temp.ok(p_cond boolean, p_name text) returns void language plpgsql as $$
begin
  if p_cond is not true then raise exception 'FAIL: %', p_name; end if;
  raise notice 'PASS: %', p_name;
end $$;

-- Start clean: only these test bookings are due.
update public.appointments set reminder_24h_sent_at = now(), reminder_1h_sent_at = now();

do $$
declare
  doc uuid := '00000000-0000-4000-c000-000000000001';
  p1 uuid := '00000000-0000-4000-a000-000000000101';
  p2 uuid := '00000000-0000-4000-a000-000000000102';
  t0 timestamptz := date_trunc('minute', now()) + interval '10 days';
  n int;
begin
  -- Booked a week ago: visit in 23 h (24 h reminder due) and one in 50 min (1 h due).
  insert into public.appointments (id, doctor_id, patient_id, start_time, end_time, created_at) values
    ('00000000-0000-4000-d000-000000000001', doc, p1, t0 + interval '23 hours', t0 + interval '23 hours 15 minutes', t0 - interval '7 days'),
    ('00000000-0000-4000-d000-000000000002', doc, p2, t0 + interval '50 minutes', t0 + interval '65 minutes', t0 - interval '7 days'),
    -- cancelled: never reminded
    ('00000000-0000-4000-d000-000000000003', doc, p1, t0 + interval '30 minutes', t0 + interval '45 minutes', t0 - interval '7 days'),
    -- booked 3 hours before the visit: no 24 h reminder straight away
    ('00000000-0000-4000-d000-000000000004', doc, p2, t0 + interval '3 hours', t0 + interval '3 hours 15 minutes', t0);
  update public.appointments set status = 'cancelled_by_patient' where id = '00000000-0000-4000-d000-000000000003';

  create temp table r1 as select * from public.claim_due_reminders(t0);
  perform pg_temp.ok((select count(*) from r1) = 2, 'two reminders are due');
  perform pg_temp.ok((select kind from r1 where appointment_id = '00000000-0000-4000-d000-000000000001') = '24h', '24 h reminder');
  perform pg_temp.ok((select kind from r1 where appointment_id = '00000000-0000-4000-d000-000000000002') = '1h', '1 h reminder');
  perform pg_temp.ok(not exists (select 1 from r1 where appointment_id = '00000000-0000-4000-d000-000000000003'), 'cancelled booking is skipped');
  perform pg_temp.ok(not exists (select 1 from r1 where appointment_id = '00000000-0000-4000-d000-000000000004'), 'just-booked visit gets no 24 h reminder');
  perform pg_temp.ok((select email from r1 where kind = '24h') = 'patient1@eggbuddy.test'
    and (select doctor_en from r1 where kind = '24h') = 'Dr. Somchai Rattanakul', 'reminder has the email and doctor');
  perform pg_temp.ok((select count(*) from public.notifications where kind like 'reminder_%') = 2, 'in-app notice for each reminder');

  select count(*) into n from public.claim_due_reminders(t0 + interval '1 minute');
  perform pg_temp.ok(n = 0, 'each reminder is sent only once');

  -- 22 h later the first visit is 1 h away: its 1 h reminder comes, once.
  select count(*) into n from public.claim_due_reminders(t0 + interval '22 hours 5 minutes')
    where appointment_id = '00000000-0000-4000-d000-000000000001' and kind = '1h';
  perform pg_temp.ok(n = 1, 'the 1 h reminder follows the 24 h one');
  perform pg_temp.ok((select count(*) from public.claim_due_reminders(t0 + interval '22 hours 10 minutes')
    where appointment_id = '00000000-0000-4000-d000-000000000001') = 0, 'and is not repeated');

  perform pg_temp.ok((select count(*) from public.audit_log
    where appointment_id = '00000000-0000-4000-d000-000000000001') = 1, 'reminder flags do not clutter the audit log');
end $$;

-- Only the server may claim reminders.
set local role authenticated;
do $$
begin
  perform public.claim_due_reminders();
  raise exception 'FAIL: patients can claim reminders';
exception when insufficient_privilege then
  raise notice 'PASS: only the server can claim reminders';
end $$;
reset role;

do $$ begin
  perform pg_temp.ok(exists (select 1 from cron.job where jobname = 'appointment-reminders' and schedule = '*/5 * * * *'),
    'scheduled every 5 minutes');
end $$;

\echo 'All reminder tests passed.'
rollback;
