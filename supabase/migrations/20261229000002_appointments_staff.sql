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
