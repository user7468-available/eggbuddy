-- EggBuddy doctor appointments: database setup for a new Supabase project.
-- Paste all of this into Supabase > SQL Editor > New query, then press Run.
-- Made from supabase/migrations/*.sql (same content, in order). No test logins or sample data.

-- ===== 20261229000001_appointments.sql =====
-- EggBuddy · Doctor appointments
-- Tables, constraints, row level security, booking rules (RPC) and audit log.
-- All timestamps are stored as timestamptz (UTC). Working hours are clinic
-- local times (Asia/Bangkok) and are converted when slots are generated.

create extension if not exists btree_gist;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.departments (
  id uuid primary key default gen_random_uuid(),
  name_th text not null check (char_length(name_th) between 1 and 80),
  name_en text not null check (char_length(name_en) between 1 and 80),
  created_at timestamptz not null default now()
);

-- One row per signed-up user. Only what PDPA allows: name, phone, email.
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  role text not null default 'patient' check (role in ('patient', 'doctor', 'admin')),
  full_name text not null default '' check (char_length(full_name) <= 120),
  phone text check (char_length(phone) <= 30),
  email text check (char_length(email) <= 200),
  consent_at timestamptz,
  language text not null default 'th' check (language in ('th', 'en')),
  created_at timestamptz not null default now()
);

create table public.doctors (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid unique references public.profiles (id) on delete set null,
  department_id uuid not null references public.departments (id),
  name_th text not null check (char_length(name_th) between 1 and 120),
  name_en text not null check (char_length(name_en) between 1 and 120),
  slot_minutes int not null default 15 check (slot_minutes in (10, 15, 20, 30)),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

-- Weekly hours, in clinic local time. weekday: 1 = Monday … 7 = Sunday (ISO).
create table public.working_hours (
  id uuid primary key default gen_random_uuid(),
  doctor_id uuid not null references public.doctors (id) on delete cascade,
  weekday smallint not null check (weekday between 1 and 7),
  start_time time not null,
  end_time time not null,
  check (start_time < end_time)
);
create index working_hours_doctor on public.working_hours (doctor_id, weekday);

-- Days off / blocked time.
create table public.time_blocks (
  id uuid primary key default gen_random_uuid(),
  doctor_id uuid not null references public.doctors (id) on delete cascade,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  reason text not null default '' check (char_length(reason) <= 200),
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  check (starts_at < ends_at)
);
create index time_blocks_doctor on public.time_blocks (doctor_id, starts_at);

create table public.appointments (
  id uuid primary key default gen_random_uuid(),
  doctor_id uuid not null references public.doctors (id),
  patient_id uuid references public.profiles (id) on delete set null,
  start_time timestamptz not null,
  end_time timestamptz not null,
  status text not null default 'booked' check (status in (
    'booked', 'completed', 'no_show', 'cancelled_by_patient',
    'cancelled_by_doctor', 'rescheduled')),
  reason text check (char_length(reason) <= 200),
  cancel_reason text check (char_length(cancel_reason) <= 200),
  rescheduled_from uuid references public.appointments (id) on delete set null,
  rescheduled_to uuid references public.appointments (id) on delete set null,
  reminder_24h_sent_at timestamptz,
  reminder_1h_sent_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (start_time < end_time)
);
-- The rule from the spec: no two active bookings for the same doctor and start.
create unique index appointments_no_double_booking
  on public.appointments (doctor_id, start_time) where status = 'booked';
-- Extra guard: active bookings of one doctor can never overlap, even if the
-- doctor's visit length changes between bookings.
alter table public.appointments add constraint appointments_no_overlap
  exclude using gist (doctor_id with =, tstzrange(start_time, end_time) with &&)
  where (status = 'booked');
create index appointments_patient on public.appointments (patient_id, start_time);
create index appointments_doctor_time on public.appointments (doctor_id, start_time);

-- A single row of clinic-wide settings (admin can change).
create table public.clinic_settings (
  id smallint primary key default 1 check (id = 1),
  cancel_cutoff_minutes int not null default 120 check (cancel_cutoff_minutes between 0 and 2880),
  booking_window_days int not null default 30 check (booking_window_days between 1 and 180),
  default_slot_minutes int not null default 15 check (default_slot_minutes in (10, 15, 20, 30)),
  reminder_24h boolean not null default true,
  reminder_1h boolean not null default true,
  email_fallback boolean not null default true,
  clinic_name text not null default 'Sukjai Clinic' check (char_length(clinic_name) <= 80),
  clinic_phone text not null default '02-123-4567' check (char_length(clinic_phone) <= 30),
  default_language text not null default 'th' check (default_language in ('th', 'en')),
  updated_at timestamptz not null default now()
);
insert into public.clinic_settings (id) values (1);

-- Every change to a booking: who, when, old -> new.
create table public.audit_log (
  id bigint generated always as identity primary key,
  appointment_id uuid references public.appointments (id) on delete set null,
  actor_id uuid,
  actor_role text,
  action text not null,
  old_value jsonb,
  new_value jsonb,
  note text,
  at timestamptz not null default now()
);
create index audit_log_appointment on public.audit_log (appointment_id, at);

-- In-app messages (doctor cancelled, reminders, admin changes).
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  appointment_id uuid references public.appointments (id) on delete cascade,
  kind text not null check (kind in ('doctor_cancelled', 'reminder_24h', 'reminder_1h', 'admin_changed')),
  data jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user on public.notifications (user_id, created_at desc);

-- Push tokens (Firebase Cloud Messaging), one row per device.
create table public.device_tokens (
  token text primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  platform text not null default 'android' check (platform in ('android', 'ios', 'web')),
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Helpers (security definer so RLS policies can call them without recursion)
-- ---------------------------------------------------------------------------

create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid();
$$;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select role = 'admin' from public.profiles where id = auth.uid()), false);
$$;

create or replace function public.my_doctor_id() returns uuid
language sql stable security definer set search_path = public as $$
  select d.id from public.doctors d
  join public.profiles p on p.id = d.profile_id and p.role = 'doctor'
  where d.profile_id = auth.uid();
$$;

create or replace function public.settings() returns public.clinic_settings
language sql stable security definer set search_path = public as $$
  select * from public.clinic_settings where id = 1;
$$;

create or replace function public.app_error(code text, msg text default null) returns void
language plpgsql as $$
begin
  -- The app reads the code from the message ("SLOT_TAKEN: …").
  raise exception using errcode = 'P0001', message = code || coalesce(': ' || msg, '');
end $$;

-- ---------------------------------------------------------------------------
-- Profiles: created by a trigger when someone signs up.
-- Patients must tick the consent box (sent as user metadata consent = true).
-- Staff are created by the admin invite function (app_metadata.staff = true).
-- ---------------------------------------------------------------------------

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  is_staff boolean := coalesce((new.raw_app_meta_data ->> 'staff')::boolean, false);
  consent boolean := coalesce((new.raw_user_meta_data ->> 'consent')::boolean, false);
begin
  if not is_staff and not consent then
    perform public.app_error('CONSENT_REQUIRED', 'Please agree to the privacy notice');
  end if;
  insert into public.profiles (id, full_name, phone, email, consent_at, language)
  values (
    new.id,
    left(coalesce(new.raw_user_meta_data ->> 'full_name', ''), 120),
    left(coalesce(new.raw_user_meta_data ->> 'phone', new.phone), 30),
    new.email,
    case when consent then now() end,
    case when new.raw_user_meta_data ->> 'language' = 'en' then 'en' else 'th' end
  );
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Users may edit their own name/phone/language, never their role or consent.
create or replace function public.protect_profile_fields() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if new.role is distinct from old.role or new.consent_at is distinct from old.consent_at
       or new.id is distinct from old.id then
      perform public.app_error('NOT_ALLOWED', 'Role and consent cannot be changed here');
    end if;
  end if;
  return new;
end $$;

create trigger profiles_protect before update on public.profiles
  for each row execute function public.protect_profile_fields();

-- ---------------------------------------------------------------------------
-- Audit log trigger: every insert/update of an appointment.
-- ---------------------------------------------------------------------------

create or replace function public.audit_appointment() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  pick text[] := array['status', 'start_time', 'end_time', 'doctor_id', 'cancel_reason', 'rescheduled_to'];
  o jsonb; n jsonb; k text;
begin
  n := (select jsonb_object_agg(key, value) from jsonb_each(to_jsonb(new)) where key = any (pick));
  if tg_op = 'UPDATE' then
    o := (select jsonb_object_agg(key, value) from jsonb_each(to_jsonb(old)) where key = any (pick));
    if o = n then return new; end if;  -- e.g. only a reminder flag changed
  end if;
  insert into public.audit_log (appointment_id, actor_id, actor_role, action, old_value, new_value, note)
  values (
    new.id, auth.uid(), coalesce(public.my_role(), 'system'),
    case when tg_op = 'INSERT' then 'created' else coalesce(new.status, 'updated') end,
    o, n, current_setting('eggbuddy.audit_note', true)
  );
  new.updated_at := now();
  return new;
end $$;

create trigger appointments_audit_ins after insert on public.appointments
  for each row execute function public.audit_appointment();
create trigger appointments_audit_upd before update on public.appointments
  for each row execute function public.audit_appointment();

-- ---------------------------------------------------------------------------
-- Slots: working hours minus blocked time minus active bookings,
-- only in the future and inside the booking window.
-- ---------------------------------------------------------------------------

create or replace function public.free_slots(p_doctor uuid, p_from date, p_to date)
returns table (start_time timestamptz, end_time timestamptz)
language sql stable security definer set search_path = public as $$
  with d as (
    select id, make_interval(mins => slot_minutes) as len
    from public.doctors where id = p_doctor and active
  ), s as (
    select g as st, g + d.len as en
    from d
    cross join generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') day
    join public.working_hours wh
      on wh.doctor_id = d.id and wh.weekday = extract(isodow from day)
    cross join lateral generate_series(
      (day::date + wh.start_time) at time zone 'Asia/Bangkok',
      ((day::date + wh.end_time) at time zone 'Asia/Bangkok') - d.len,
      d.len) g
  )
  select s.st, s.en from s
  where s.st > now()
    and s.st < now() + make_interval(days => (public.settings()).booking_window_days)
    and not exists (
      select 1 from public.time_blocks b
      where b.doctor_id = p_doctor and tstzrange(b.starts_at, b.ends_at) && tstzrange(s.st, s.en))
    and not exists (
      select 1 from public.appointments a
      where a.doctor_id = p_doctor and a.status = 'booked'
        and tstzrange(a.start_time, a.end_time) && tstzrange(s.st, s.en))
  order by s.st;
$$;

-- The next free slots of a doctor on or after a time (used to offer new times).
create or replace function public.next_free_slots(p_doctor uuid, p_after timestamptz, p_count int default 3)
returns table (start_time timestamptz, end_time timestamptz)
language sql stable security definer set search_path = public as $$
  select f.start_time, f.end_time
  from public.free_slots(
    p_doctor,
    (greatest(p_after, now()) at time zone 'Asia/Bangkok')::date,
    ((now() at time zone 'Asia/Bangkok')::date + (public.settings()).booking_window_days)) f
  where f.start_time >= p_after
  order by f.start_time
  limit least(greatest(p_count, 1), 10);
$$;

create or replace function public.is_free_slot(p_doctor uuid, p_start timestamptz)
returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.free_slots(
      p_doctor,
      (p_start at time zone 'Asia/Bangkok')::date,
      (p_start at time zone 'Asia/Bangkok')::date) f
    where f.start_time = p_start);
$$;

-- Can a patient still change this booking themselves?
create or replace function public.before_cutoff(p_start timestamptz) returns boolean
language sql stable security definer set search_path = public as $$
  select now() <= p_start - make_interval(mins => (public.settings()).cancel_cutoff_minutes);
$$;

-- ---------------------------------------------------------------------------
-- Booking rules (the app only changes bookings through these functions)
-- ---------------------------------------------------------------------------

create or replace function public.book_appointment(p_doctor uuid, p_start timestamptz, p_reason text default null)
returns public.appointments
language plpgsql security definer set search_path = public as $$
declare
  me public.profiles;
  slot_len int;
  row public.appointments;
begin
  select * into me from public.profiles where id = auth.uid();
  if me.id is null then perform public.app_error('NOT_SIGNED_IN'); end if;
  if me.role <> 'patient' then perform public.app_error('PATIENTS_ONLY'); end if;
  if me.consent_at is null then perform public.app_error('CONSENT_REQUIRED'); end if;
  if char_length(coalesce(p_reason, '')) > 200 then perform public.app_error('REASON_TOO_LONG'); end if;
  select slot_minutes into slot_len from public.doctors where id = p_doctor and active;
  if slot_len is null then perform public.app_error('DOCTOR_NOT_FOUND'); end if;
  if not public.is_free_slot(p_doctor, p_start) then perform public.app_error('SLOT_TAKEN'); end if;
  begin
    insert into public.appointments (doctor_id, patient_id, start_time, end_time, reason)
    values (p_doctor, me.id, p_start, p_start + make_interval(mins => slot_len), nullif(trim(p_reason), ''))
    returning * into row;
  exception when unique_violation or exclusion_violation then
    perform public.app_error('SLOT_TAKEN');
  end;
  return row;
end $$;

create or replace function public.cancel_my_appointment(p_id uuid)
returns public.appointments
language plpgsql security definer set search_path = public as $$
declare a public.appointments;
begin
  select * into a from public.appointments where id = p_id for update;
  if a.id is null or a.patient_id is distinct from auth.uid() then perform public.app_error('NOT_FOUND'); end if;
  if a.status <> 'booked' then perform public.app_error('NOT_ACTIVE'); end if;
  if not public.before_cutoff(a.start_time) then perform public.app_error('CUTOFF_PASSED'); end if;
  update public.appointments set status = 'cancelled_by_patient' where id = p_id returning * into a;
  return a;
end $$;

create or replace function public.reschedule_my_appointment(p_id uuid, p_new_start timestamptz)
returns public.appointments
language plpgsql security definer set search_path = public as $$
declare a public.appointments; n public.appointments; slot_len int;
begin
  select * into a from public.appointments where id = p_id for update;
  if a.id is null or a.patient_id is distinct from auth.uid() then perform public.app_error('NOT_FOUND'); end if;
  if a.status <> 'booked' then perform public.app_error('NOT_ACTIVE'); end if;
  if not public.before_cutoff(a.start_time) then perform public.app_error('CUTOFF_PASSED'); end if;
  if not public.is_free_slot(a.doctor_id, p_new_start) then perform public.app_error('SLOT_TAKEN'); end if;
  select slot_minutes into slot_len from public.doctors where id = a.doctor_id;
  -- Free the old slot first, then take the new one, in the same transaction.
  update public.appointments set status = 'rescheduled' where id = p_id;
  begin
    insert into public.appointments (doctor_id, patient_id, start_time, end_time, reason, rescheduled_from)
    values (a.doctor_id, a.patient_id, p_new_start, p_new_start + make_interval(mins => slot_len), a.reason, a.id)
    returning * into n;
  exception when unique_violation or exclusion_violation then
    perform public.app_error('SLOT_TAKEN');
  end;
  update public.appointments set rescheduled_to = n.id where id = p_id;
  return n;
end $$;

-- Doctor (own bookings) or admin: completed / no-show.
create or replace function public.mark_appointment(p_id uuid, p_status text)
returns public.appointments
language plpgsql security definer set search_path = public as $$
declare a public.appointments;
begin
  if p_status not in ('completed', 'no_show') then perform public.app_error('BAD_STATUS'); end if;
  select * into a from public.appointments where id = p_id for update;
  if a.id is null or not (public.is_admin() or a.doctor_id = public.my_doctor_id()) then
    perform public.app_error('NOT_FOUND');
  end if;
  if a.status <> 'booked' then perform public.app_error('NOT_ACTIVE'); end if;
  if a.start_time > now() + interval '15 minutes' then perform public.app_error('TOO_EARLY'); end if;
  update public.appointments set status = p_status where id = p_id returning * into a;
  return a;
end $$;

-- Tell the patient their visit was cancelled by the doctor (offers are looked
-- up live in the app with next_free_slots, so they are never out of date).
create or replace function public.notify_doctor_cancel(a public.appointments)
returns void language plpgsql security definer set search_path = public as $$
begin
  if a.patient_id is null then return; end if;
  insert into public.notifications (user_id, appointment_id, kind, data)
  values (a.patient_id, a.id, 'doctor_cancelled', jsonb_build_object(
    'reason', a.cancel_reason, 'start_time', a.start_time, 'doctor_id', a.doctor_id));
end $$;

-- Doctor (own) or admin cancels one booking. A reason is required.
create or replace function public.doctor_cancel_appointment(p_id uuid, p_reason text)
returns public.appointments
language plpgsql security definer set search_path = public as $$
declare a public.appointments;
begin
  if char_length(trim(coalesce(p_reason, ''))) = 0 then perform public.app_error('REASON_REQUIRED'); end if;
  if char_length(p_reason) > 200 then perform public.app_error('REASON_TOO_LONG'); end if;
  select * into a from public.appointments where id = p_id for update;
  if a.id is null or not (public.is_admin() or a.doctor_id = public.my_doctor_id()) then
    perform public.app_error('NOT_FOUND');
  end if;
  if a.status <> 'booked' then perform public.app_error('NOT_ACTIVE'); end if;
  update public.appointments set status = 'cancelled_by_doctor', cancel_reason = trim(p_reason)
    where id = p_id returning * into a;
  perform public.notify_doctor_cancel(a);
  return a;
end $$;

-- How many active bookings fall inside a time range (shown before blocking).
create or replace function public.count_bookings_in_range(p_doctor uuid, p_starts timestamptz, p_ends timestamptz)
returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from public.appointments a
  where a.doctor_id = p_doctor and a.status = 'booked'
    and tstzrange(a.start_time, a.end_time) && tstzrange(p_starts, p_ends)
    and (public.is_admin() or p_doctor = public.my_doctor_id());
$$;

-- Block time; bookings inside it are cancelled by the doctor with the reason.
create or replace function public.block_time(p_doctor uuid, p_starts timestamptz, p_ends timestamptz, p_reason text)
returns int
language plpgsql security definer set search_path = public as $$
declare a public.appointments; n int := 0;
begin
  if not (public.is_admin() or p_doctor = public.my_doctor_id()) then perform public.app_error('NOT_ALLOWED'); end if;
  if p_ends <= p_starts then perform public.app_error('BAD_RANGE'); end if;
  if char_length(trim(coalesce(p_reason, ''))) = 0 then perform public.app_error('REASON_REQUIRED'); end if;
  insert into public.time_blocks (doctor_id, starts_at, ends_at, reason, created_by)
  values (p_doctor, p_starts, p_ends, left(trim(p_reason), 200), auth.uid());
  for a in
    select * from public.appointments
    where doctor_id = p_doctor and status = 'booked'
      and tstzrange(start_time, end_time) && tstzrange(p_starts, p_ends)
    for update
  loop
    update public.appointments set status = 'cancelled_by_doctor', cancel_reason = left(trim(p_reason), 200)
      where id = a.id returning * into a;
    perform public.notify_doctor_cancel(a);
    n := n + 1;
  end loop;
  return n;
end $$;

-- Doctor: change own visit length (affects new bookings only).
create or replace function public.set_my_slot_minutes(p_minutes int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if public.my_doctor_id() is null then perform public.app_error('NOT_ALLOWED'); end if;
  update public.doctors set slot_minutes = p_minutes where id = public.my_doctor_id();
end $$;

-- Admin override: move, change status or cancel, any time. Reason required.
create or replace function public.admin_override(
  p_id uuid, p_action text, p_reason text,
  p_new_start timestamptz default null, p_new_status text default null)
returns public.appointments
language plpgsql security definer set search_path = public as $$
declare a public.appointments; slot_len int;
begin
  if not public.is_admin() then perform public.app_error('NOT_ALLOWED'); end if;
  if char_length(trim(coalesce(p_reason, ''))) = 0 then perform public.app_error('REASON_REQUIRED'); end if;
  perform set_config('eggbuddy.audit_note', left(trim(p_reason), 200), true);
  select * into a from public.appointments where id = p_id for update;
  if a.id is null then perform public.app_error('NOT_FOUND'); end if;

  if p_action = 'move' then
    if p_new_start is null then perform public.app_error('BAD_RANGE'); end if;
    if a.status <> 'booked' then perform public.app_error('NOT_ACTIVE'); end if;
    select slot_minutes into slot_len from public.doctors where id = a.doctor_id;
    begin
      update public.appointments
        set start_time = p_new_start, end_time = p_new_start + make_interval(mins => slot_len),
            reminder_24h_sent_at = null, reminder_1h_sent_at = null
        where id = p_id returning * into a;
    exception when unique_violation or exclusion_violation then
      perform public.app_error('SLOT_TAKEN');
    end;
  elsif p_action = 'status' then
    if p_new_status not in ('booked', 'completed', 'no_show', 'cancelled_by_patient', 'cancelled_by_doctor') then
      perform public.app_error('BAD_STATUS');
    end if;
    begin
      update public.appointments set status = p_new_status,
        cancel_reason = case when p_new_status like 'cancelled%' then left(trim(p_reason), 200) else cancel_reason end
        where id = p_id returning * into a;
    exception when unique_violation or exclusion_violation then
      perform public.app_error('SLOT_TAKEN');
    end;
  elsif p_action = 'cancel' then
    update public.appointments set status = 'cancelled_by_doctor', cancel_reason = left(trim(p_reason), 200)
      where id = p_id returning * into a;
    perform public.notify_doctor_cancel(a);
  else
    perform public.app_error('BAD_ACTION');
  end if;

  if a.patient_id is not null and p_action <> 'cancel' then
    insert into public.notifications (user_id, appointment_id, kind, data)
    values (a.patient_id, a.id, 'admin_changed', jsonb_build_object('reason', trim(p_reason)));
  end if;
  return a;
end $$;

-- Patient: delete my account. Future bookings are cancelled, past bookings stay
-- as "Deleted patient" without the reason, then the login is removed.
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
declare me uuid := auth.uid();
begin
  if me is null then perform public.app_error('NOT_SIGNED_IN'); end if;
  if public.my_role() <> 'patient' then perform public.app_error('STAFF_ACCOUNT'); end if;
  update public.appointments set status = 'cancelled_by_patient'
    where patient_id = me and status = 'booked' and start_time > now();
  update public.appointments set reason = null, patient_id = null where patient_id = me;
  delete from auth.users where id = me;  -- cascades to profiles, tokens, notifications
end $$;

-- ---------------------------------------------------------------------------
-- Row level security
-- ---------------------------------------------------------------------------

alter table public.departments enable row level security;
alter table public.profiles enable row level security;
alter table public.doctors enable row level security;
alter table public.working_hours enable row level security;
alter table public.time_blocks enable row level security;
alter table public.appointments enable row level security;
alter table public.clinic_settings enable row level security;
alter table public.audit_log enable row level security;
alter table public.notifications enable row level security;
alter table public.device_tokens enable row level security;

-- Departments and doctors: everyone signed in can read; admin writes.
create policy departments_read on public.departments for select to authenticated using (true);
create policy departments_admin on public.departments for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy doctors_read on public.doctors for select to authenticated
  using (active or public.is_admin() or profile_id = auth.uid());
create policy doctors_admin on public.doctors for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Working hours: readable (slots), written by the doctor themself or admin.
create policy hours_read on public.working_hours for select to authenticated using (true);
create policy hours_write on public.working_hours for all to authenticated
  using (public.is_admin() or doctor_id = public.my_doctor_id())
  with check (public.is_admin() or doctor_id = public.my_doctor_id());

-- Time blocks: own doctor or admin (patients get free slots from free_slots()).
create policy blocks_read on public.time_blocks for select to authenticated
  using (public.is_admin() or doctor_id = public.my_doctor_id());
create policy blocks_delete on public.time_blocks for delete to authenticated
  using (public.is_admin() or doctor_id = public.my_doctor_id());

-- Profiles: own row; doctors see their own patients; admin sees all.
create policy profiles_own on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin()
    or exists (select 1 from public.appointments a
               where a.patient_id = profiles.id and a.doctor_id = public.my_doctor_id()));
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());

-- Appointments: patients see only their own, doctors only their own schedule,
-- admins everything. No direct writes: only through the functions above.
create policy appointments_read on public.appointments for select to authenticated
  using (patient_id = auth.uid() or doctor_id = public.my_doctor_id() or public.is_admin());

create policy settings_read on public.clinic_settings for select to authenticated using (true);
create policy settings_admin on public.clinic_settings for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy audit_admin on public.audit_log for select to authenticated using (public.is_admin());

create policy notifications_own on public.notifications for select to authenticated using (user_id = auth.uid());
create policy notifications_mark_read on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy tokens_own on public.device_tokens for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Signed-in users reach the tables only through the row level security
-- policies above (every table has RLS on). Granted here on purpose, so the
-- setup also works on projects where "Grant API access to new tables
-- automatically" is off. The server (Edge Functions) uses service_role.
grant select, insert, update, delete on all tables in schema public to authenticated;
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to authenticated, service_role;

-- Nothing for anonymous users.
revoke all on all tables in schema public from anon;
revoke execute on all functions in schema public from anon, public;
grant execute on function
  public.free_slots(uuid, date, date),
  public.next_free_slots(uuid, timestamptz, int),
  public.book_appointment(uuid, timestamptz, text),
  public.cancel_my_appointment(uuid),
  public.reschedule_my_appointment(uuid, timestamptz),
  public.mark_appointment(uuid, text),
  public.doctor_cancel_appointment(uuid, text),
  public.count_bookings_in_range(uuid, timestamptz, timestamptz),
  public.block_time(uuid, timestamptz, timestamptz, text),
  public.set_my_slot_minutes(int),
  public.admin_override(uuid, text, text, timestamptz, text),
  public.delete_my_account(),
  public.my_role(), public.is_admin(), public.my_doctor_id()
  to authenticated;
-- Internal helpers stay callable by the trigger/definer functions only.
grant execute on function public.handle_new_user() to supabase_auth_admin;

-- ===== 20261229000002_appointments_staff.sql =====
-- Staff helpers used by the doctor and admin screens.

-- Replace a doctor's weekly hours and visit length in one transaction.
-- p_hours: [{"weekday":1,"start_time":"09:00","end_time":"12:00"}, …]
create or replace function public.set_working_hours(p_doctor uuid, p_slot_minutes int, p_hours jsonb)
returns void
language plpgsql security definer set search_path = public as $$
declare h jsonb;
begin
  if not (public.is_admin() or p_doctor = public.my_doctor_id()) then perform public.app_error('NOT_ALLOWED'); end if;
  if p_slot_minutes not in (10, 15, 20, 30) then perform public.app_error('BAD_RANGE'); end if;
  delete from public.working_hours where doctor_id = p_doctor;
  for h in select * from jsonb_array_elements(coalesce(p_hours, '[]'::jsonb)) loop
    insert into public.working_hours (doctor_id, weekday, start_time, end_time)
    values (p_doctor, (h ->> 'weekday')::smallint, (h ->> 'start_time')::time, (h ->> 'end_time')::time);
  end loop;
  -- Overlapping periods on one day are refused.
  if exists (
    select 1 from public.working_hours a join public.working_hours b
      on a.doctor_id = b.doctor_id and a.weekday = b.weekday and a.id < b.id
     and a.start_time < b.end_time and b.start_time < a.end_time
    where a.doctor_id = p_doctor) then
    perform public.app_error('BAD_RANGE', 'Periods overlap');
  end if;
  update public.doctors set slot_minutes = p_slot_minutes where id = p_doctor;
end $$;

-- Audit log with names, newest first (admin only).
create or replace function public.audit_feed(p_appointment uuid default null, p_limit int default 30)
returns table (
  at timestamptz, action text, actor_role text, actor_name text, appointment_id uuid,
  patient_name text, old_value jsonb, new_value jsonb, note text)
language sql stable security definer set search_path = public as $$
  select l.at, l.action, l.actor_role, coalesce(ap.full_name, 'System'), l.appointment_id,
         coalesce(pp.full_name, 'Deleted patient'), l.old_value, l.new_value, l.note
  from public.audit_log l
  left join public.profiles ap on ap.id = l.actor_id
  left join public.appointments a on a.id = l.appointment_id
  left join public.profiles pp on pp.id = a.patient_id
  where public.is_admin() and (p_appointment is null or l.appointment_id = p_appointment)
  order by l.at desc, l.id desc
  limit least(greatest(p_limit, 1), 200);
$$;

-- Number of doctors per department (admin Departments screen).
create or replace view public.department_doctor_counts with (security_invoker = true) as
  select d.id as department_id, count(doc.id)::int as doctors
  from public.departments d left join public.doctors doc on doc.department_id = d.id
  group by d.id;
grant select on public.department_doctor_counts to authenticated;

-- Staff accounts are linked by the invite-staff Edge Function (service role).
create or replace function public.link_staff(p_profile uuid, p_role text, p_doctor uuid default null)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_role not in ('doctor', 'admin') then perform public.app_error('BAD_STATUS'); end if;
  update public.profiles set role = p_role where id = p_profile;
  if p_doctor is not null then
    update public.doctors set profile_id = null where profile_id = p_profile and id <> p_doctor;
    update public.doctors set profile_id = p_profile where id = p_doctor;
  end if;
end $$;

revoke execute on function public.set_working_hours(uuid, int, jsonb), public.audit_feed(uuid, int),
  public.link_staff(uuid, text, uuid) from anon, public;
grant execute on function public.set_working_hours(uuid, int, jsonb), public.audit_feed(uuid, int) to authenticated;
grant execute on function public.link_staff(uuid, text, uuid) to service_role;

-- The clinic name and phone are shown before sign-in (sign-in screen,
-- "please call the clinic"), so anyone may read the settings row. It holds
-- no personal data.
create policy settings_read_anon on public.clinic_settings for select to anon using (true);
grant select on public.clinic_settings to anon;

-- Pending staff invites. The invite-staff Edge Function adds the email here
-- just before it creates the login, so the sign-up check below lets staff in
-- without the patient consent box. Only the server can read or write it.
create table public.staff_invites (
  email text primary key,
  created_at timestamptz not null default now()
);
alter table public.staff_invites enable row level security;
revoke all on public.staff_invites from anon, authenticated, public;
grant all on public.staff_invites to service_role;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  invited boolean;
  is_staff boolean;
  consent boolean := coalesce((new.raw_user_meta_data ->> 'consent')::boolean, false);
begin
  delete from public.staff_invites where email = lower(new.email) returning true into invited;
  is_staff := coalesce(invited, false) or coalesce((new.raw_app_meta_data ->> 'staff')::boolean, false);
  if not is_staff and not consent then
    perform public.app_error('CONSENT_REQUIRED', 'Please agree to the privacy notice');
  end if;
  insert into public.profiles (id, full_name, phone, email, consent_at, language)
  values (
    new.id,
    left(coalesce(new.raw_user_meta_data ->> 'full_name', ''), 120),
    left(coalesce(new.raw_user_meta_data ->> 'phone', new.phone), 30),
    new.email,
    case when consent then now() end,
    case when new.raw_user_meta_data ->> 'language' = 'en' then 'en' else 'th' end
  );
  return new;
end $$;

-- ===== 20261229000003_appointment_reminders.sql =====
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

