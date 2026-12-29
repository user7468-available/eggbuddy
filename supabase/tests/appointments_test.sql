-- Database tests: slot generation, double booking, cancel cutoff, RLS, audit.
-- Run against the local stack after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/appointments_test.sql
-- Everything runs in one transaction that is rolled back at the end.

\set ON_ERROR_STOP 1
begin;

create function pg_temp.act(p_user uuid) returns void language plpgsql as $$
begin
  if p_user is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'postgres', true);
  else
    perform set_config('request.jwt.claims',
      json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
    perform set_config('role', 'authenticated', true);
  end if;
end $$;

-- Runs p_sql and checks it fails with a message starting with p_code.
create function pg_temp.expect_error(p_sql text, p_code text) returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if sqlerrm like p_code || '%' then return; end if;
    raise exception 'FAIL: expected % but got: %', p_code, sqlerrm;
  end;
  raise exception 'FAIL: expected % but the statement worked: %', p_code, p_sql;
end $$;

create function pg_temp.ok(p_cond boolean, p_name text) returns void language plpgsql as $$
begin
  if p_cond is not true then raise exception 'FAIL: %', p_name; end if;
  raise notice 'PASS: %', p_name;
end $$;

-- A test doctor who works every day 08:00–17:00 (Bangkok), 15-minute visits.
insert into public.doctors (id, department_id, name_th, name_en, slot_minutes)
values ('00000000-0000-4000-c000-0000000000aa', '00000000-0000-4000-b000-000000000001', 'หมอทดสอบ', 'Dr. Test', 15);
insert into public.working_hours (doctor_id, weekday, start_time, end_time)
select '00000000-0000-4000-c000-0000000000aa', d, '08:00', '17:00' from generate_series(1, 7) d;

create temp table t as select
  ((now() at time zone 'Asia/Bangkok')::date + 1) as tomorrow,
  '00000000-0000-4000-c000-0000000000aa'::uuid as doc,
  '00000000-0000-4000-a000-000000000101'::uuid as p1,
  '00000000-0000-4000-a000-000000000102'::uuid as p2,
  '00000000-0000-4000-a000-000000000011'::uuid as dr_somchai,
  '00000000-0000-4000-a000-000000000001'::uuid as admin;
grant select on t to authenticated;

create function pg_temp.at(p_hm text) returns timestamptz language sql as $$
  select ((select tomorrow from t) + p_hm::time) at time zone 'Asia/Bangkok';
$$;

-- ---------------------------------------------------------------- slots
do $$
declare v t;
begin
  select * into v from t;
  perform pg_temp.ok((select count(*) from public.free_slots(v.doc, v.tomorrow, v.tomorrow)) = 36,
    'slots: 08:00–17:00 at 15 min = 36 slots');
  perform pg_temp.ok((select min(start_time) from public.free_slots(v.doc, v.tomorrow, v.tomorrow)) = pg_temp.at('08:00'),
    'slots: first slot is 08:00 Bangkok (stored as UTC)');
  perform pg_temp.ok((select max(start_time) from public.free_slots(v.doc, v.tomorrow, v.tomorrow)) = pg_temp.at('16:45'),
    'slots: last slot ends exactly at 17:00');

  insert into public.time_blocks (doctor_id, starts_at, ends_at, reason)
  values (v.doc, pg_temp.at('10:00'), pg_temp.at('11:00'), 'Meeting');
  perform pg_temp.ok((select count(*) from public.free_slots(v.doc, v.tomorrow, v.tomorrow)) = 32,
    'slots: a 1-hour block removes 4 slots');

  update public.doctors set slot_minutes = 20 where id = v.doc;
  perform pg_temp.ok((select count(*) from public.free_slots(v.doc, v.tomorrow, v.tomorrow)
                      where start_time < pg_temp.at('09:00')) = 3,
    'slots: per-doctor visit length (20 min → 3 slots per hour)');
  update public.doctors set slot_minutes = 15 where id = v.doc;

  perform pg_temp.ok(not exists (select 1 from public.free_slots(v.doc, v.tomorrow - 1, v.tomorrow - 1)
                                 where start_time <= now()),
    'slots: no slots in the past');
  perform pg_temp.ok((select count(*) from public.free_slots(v.doc, v.tomorrow + 40, v.tomorrow + 40)) = 0,
    'slots: nothing beyond the 30-day booking window');
  delete from public.time_blocks where doctor_id = v.doc;
end $$;

-- ------------------------------------------------------- double booking
do $$
declare v t; a public.appointments;
begin
  select * into v from t;
  perform pg_temp.act(v.p1);
  select * into a from public.book_appointment(v.doc, pg_temp.at('13:00'), 'Back pain');
  perform pg_temp.ok(a.status = 'booked' and a.end_time = pg_temp.at('13:15'), 'booking: patient books a free slot');
  perform pg_temp.ok((select count(*) from public.free_slots(v.doc, v.tomorrow, v.tomorrow)) = 35,
    'slots: a booking removes its slot');

  perform pg_temp.act(v.p2);
  perform pg_temp.expect_error(format('select public.book_appointment(%L, %L)', v.doc, pg_temp.at('13:00')), 'SLOT_TAKEN');
  perform pg_temp.ok(true, 'booking: a second patient cannot take the same slot');
  perform pg_temp.expect_error(format('select public.book_appointment(%L, %L)', v.doc, pg_temp.at('13:05')), 'SLOT_TAKEN');
  perform pg_temp.ok(true, 'booking: a time that is not on the slot grid is refused');
  perform pg_temp.expect_error(format('select public.book_appointment(%L, %L)', v.doc, pg_temp.at('18:00')), 'SLOT_TAKEN');
  perform pg_temp.ok(true, 'booking: a time outside working hours is refused');

  -- The database itself refuses doubles, even without the app or the function.
  perform pg_temp.act(null);
  begin
    insert into public.appointments (doctor_id, patient_id, start_time, end_time)
    values (v.doc, v.p2, pg_temp.at('13:00'), pg_temp.at('13:15'));
    raise exception 'FAIL: duplicate insert worked';
  exception when unique_violation then
    perform pg_temp.ok(true, 'constraint: unique (doctor_id, start_time) for active bookings');
  end;
  begin
    insert into public.appointments (doctor_id, patient_id, start_time, end_time)
    values (v.doc, v.p2, pg_temp.at('12:50'), pg_temp.at('13:10'));
    raise exception 'FAIL: overlapping insert worked';
  exception when exclusion_violation then
    perform pg_temp.ok(true, 'constraint: overlapping active bookings are refused');
  end;
  -- A cancelled booking frees the slot.
  update public.appointments set status = 'cancelled_by_patient' where id = a.id;
  insert into public.appointments (doctor_id, patient_id, start_time, end_time)
  values (v.doc, v.p2, pg_temp.at('13:00'), pg_temp.at('13:15'));
  perform pg_temp.ok(true, 'constraint: a cancelled booking frees the slot');
end $$;

-- ------------------------------------------------------- cancel cutoff
do $$
declare v t; a public.appointments; b public.appointments;
begin
  select * into v from t;
  perform pg_temp.act(v.p1);
  select * into a from public.book_appointment(v.doc, pg_temp.at('15:00'));

  perform pg_temp.act(null);
  update public.clinic_settings set cancel_cutoff_minutes = 2880;  -- 48 h: tomorrow is inside the cutoff
  perform pg_temp.act(v.p1);
  perform pg_temp.expect_error(format('select public.cancel_my_appointment(%L)', a.id), 'CUTOFF_PASSED');
  perform pg_temp.ok(true, 'cutoff: cancel is refused inside the cutoff');
  perform pg_temp.expect_error(format('select public.reschedule_my_appointment(%L, %L)', a.id, pg_temp.at('15:30')), 'CUTOFF_PASSED');
  perform pg_temp.ok(true, 'cutoff: reschedule is refused inside the cutoff');

  perform pg_temp.act(null);
  update public.clinic_settings set cancel_cutoff_minutes = 120;  -- back to 2 h
  perform pg_temp.act(v.p1);
  select * into b from public.reschedule_my_appointment(a.id, pg_temp.at('15:30'));
  perform pg_temp.ok(b.start_time = pg_temp.at('15:30') and b.rescheduled_from = a.id,
    'reschedule: new booking linked to the old one');
  perform pg_temp.ok((select status from public.appointments where id = a.id) = 'rescheduled'
    and (select rescheduled_to from public.appointments where id = a.id) = b.id,
    'reschedule: old booking becomes rescheduled');
  perform public.cancel_my_appointment(b.id);
  perform pg_temp.ok((select status from public.appointments where id = b.id) = 'cancelled_by_patient',
    'cutoff: cancel works before the cutoff');

  perform pg_temp.act(v.p2);
  perform pg_temp.expect_error(format('select public.cancel_my_appointment(%L)', a.id), 'NOT_FOUND');
  perform pg_temp.ok(true, 'cancel: nobody can cancel someone else''s booking');
end $$;

-- ----------------------------------------------------------------- RLS
do $$
declare v t; mine int; cnt int;
begin
  select * into v from t;
  perform pg_temp.act(v.p2);
  perform pg_temp.ok((select count(*) from public.appointments
                      where patient_id = '00000000-0000-4000-a000-000000000101') = 0,
    'RLS: a patient cannot see another patient''s bookings');
  perform pg_temp.ok((select count(*) from public.appointments where patient_id <> v.p2) = 0,
    'RLS: a patient sees only their own bookings');
  perform pg_temp.ok((select count(*) from public.profiles) = 1, 'RLS: a patient sees only their own profile');
  perform pg_temp.ok((select count(*) from public.audit_log) = 0, 'RLS: patients cannot read the audit log');
  perform pg_temp.expect_error(format(
    'insert into public.appointments (doctor_id, patient_id, start_time, end_time) values (%L, %L, %L, %L)',
    v.doc, v.p2, pg_temp.at('16:00'), pg_temp.at('16:15')), 'new row violates row-level security');
  perform pg_temp.ok(true, 'RLS: no direct inserts, only through the booking function');
  perform pg_temp.expect_error(format('update public.profiles set role = %L where id = %L', 'admin', v.p2), 'NOT_ALLOWED');
  perform pg_temp.ok(true, 'RLS: a patient cannot make themselves admin');

  perform pg_temp.act(v.dr_somchai);
  perform pg_temp.ok((select count(*) from public.appointments
                      where doctor_id <> '00000000-0000-4000-c000-000000000001') = 0
    and (select count(*) from public.appointments) > 0,
    'RLS: a doctor sees only their own schedule');
  perform pg_temp.act('00000000-0000-4000-a000-000000000013');  -- Dr. Anan: only Malee booked with him
  perform pg_temp.ok((select count(*) from public.profiles where role = 'patient') = 1
    and (select full_name from public.profiles where role = 'patient') = 'Malee Jaidee',
    'RLS: a doctor sees only their own patients');

  perform pg_temp.act(v.admin);
  perform pg_temp.ok((select count(distinct doctor_id) from public.appointments) >= 3, 'RLS: admin sees every booking');
  perform pg_temp.ok((select count(*) from public.audit_log) > 0, 'RLS: admin can read the audit log');
end $$;

-- ------------------------------------------- doctor cancel, offers, audit
do $$
declare v t; a public.appointments; n int;
begin
  select * into v from t;
  perform pg_temp.act(v.p1);
  select * into a from public.book_appointment('00000000-0000-4000-c000-000000000001',
    (select start_time from public.next_free_slots('00000000-0000-4000-c000-000000000001', now() + interval '3 days', 1)));
  perform pg_temp.act(v.dr_somchai);
  perform pg_temp.expect_error(format('select public.doctor_cancel_appointment(%L, %L)', a.id, ' '), 'REASON_REQUIRED');
  perform pg_temp.ok(true, 'doctor cancel: a reason is required');
  perform public.doctor_cancel_appointment(a.id, 'Medical conference');
  perform pg_temp.act(v.p1);
  perform pg_temp.ok(exists (select 1 from public.notifications where appointment_id = a.id and kind = 'doctor_cancelled'),
    'doctor cancel: the patient gets a notification');
  perform pg_temp.ok((select count(*) from public.next_free_slots(a.doctor_id, a.start_time, 3)) = 3,
    'doctor cancel: the next 3 free slots are offered');

  perform pg_temp.act(v.admin);
  perform pg_temp.ok((select count(*) from public.audit_log where appointment_id = a.id) = 2
    and (select actor_role from public.audit_log where appointment_id = a.id and action = 'cancelled_by_doctor') = 'doctor'
    and (select old_value ->> 'status' from public.audit_log where appointment_id = a.id and action = 'cancelled_by_doctor') = 'booked',
    'audit: who, when and old → new are logged');

  -- Block time cancels bookings inside it.
  perform pg_temp.act(v.p2);
  perform public.book_appointment(v.doc, pg_temp.at('09:00'));
  perform pg_temp.act(v.admin);
  perform pg_temp.ok(public.count_bookings_in_range(v.doc, pg_temp.at('08:00'), pg_temp.at('12:00')) = 1,
    'block: shows how many bookings are inside');
  n := public.block_time(v.doc, pg_temp.at('08:00'), pg_temp.at('12:00'), 'Holiday');
  perform pg_temp.ok(n = 1 and (select count(*) from public.free_slots(v.doc, v.tomorrow, v.tomorrow)
                                 where start_time < pg_temp.at('12:00')) = 0,
    'block: bookings inside are cancelled and the time is no longer free');
end $$;

-- ------------------------------------------------- consent, delete account
do $$
declare v t;
begin
  select * into v from t;
  perform pg_temp.act(null);
  perform pg_temp.expect_error($q$
    insert into auth.users (instance_id, id, aud, role, email, raw_app_meta_data, raw_user_meta_data)
    values ('00000000-0000-0000-0000-000000000000', gen_random_uuid(), 'authenticated', 'authenticated',
            'noconsent@eggbuddy.test', '{}', '{"full_name":"No Consent"}')$q$, 'CONSENT_REQUIRED');
  perform pg_temp.ok(true, 'PDPA: sign-up without the consent box is refused');

  perform pg_temp.act(v.p2);
  perform public.delete_my_account();
  perform pg_temp.act(null);
  perform pg_temp.ok(not exists (select 1 from auth.users where id = v.p2)
    and not exists (select 1 from public.profiles where id = v.p2)
    and exists (select 1 from public.appointments where patient_id is null and status = 'completed'),
    'PDPA: delete my account removes the person, keeps anonymous history');
end $$;

\echo 'All database tests passed.'
rollback;
