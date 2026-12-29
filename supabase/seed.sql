-- Test data for LOCAL development and testing only (supabase db reset).
-- Every test login uses the password: Test1234!
--   admin@eggbuddy.test        Admin Nok (clinic admin)
--   dr.somchai@eggbuddy.test   Dr. Somchai Rattanakul (Internal Medicine, 15 min)
--   dr.ploy@eggbuddy.test      Dr. Ploy Siriwan (Internal Medicine, 20 min)
--   dr.anan@eggbuddy.test      Dr. Anan Chaiyaporn (Orthopedics, 15 min)
--   patient1@eggbuddy.test … patient5@eggbuddy.test

create or replace function pg_temp.add_user(p_id uuid, p_email text, p_name text, p_phone text, p_staff boolean)
returns void language plpgsql as $$
begin
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, email_change, email_change_token_new, recovery_token)
  values ('00000000-0000-0000-0000-000000000000', p_id, 'authenticated', 'authenticated', p_email,
    extensions.crypt('Test1234!', extensions.gen_salt('bf')), now(),
    jsonb_build_object('provider', 'email', 'providers', jsonb_build_array('email'), 'staff', p_staff),
    jsonb_build_object('full_name', p_name, 'phone', p_phone, 'consent', not p_staff),
    now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), p_id, p_id::text,
    jsonb_build_object('sub', p_id::text, 'email', p_email, 'email_verified', true),
    'email', now(), now(), now());
end $$;

select pg_temp.add_user('00000000-0000-4000-a000-000000000001', 'admin@eggbuddy.test', 'Admin Nok', '0810000001', true);
select pg_temp.add_user('00000000-0000-4000-a000-000000000011', 'dr.somchai@eggbuddy.test', 'Dr. Somchai Rattanakul', '0810000011', true);
select pg_temp.add_user('00000000-0000-4000-a000-000000000012', 'dr.ploy@eggbuddy.test', 'Dr. Ploy Siriwan', '0810000012', true);
select pg_temp.add_user('00000000-0000-4000-a000-000000000013', 'dr.anan@eggbuddy.test', 'Dr. Anan Chaiyaporn', '0810000013', true);
select pg_temp.add_user('00000000-0000-4000-a000-000000000101', 'patient1@eggbuddy.test', 'Malee Jaidee', '0891110001', false);
select pg_temp.add_user('00000000-0000-4000-a000-000000000102', 'patient2@eggbuddy.test', 'Prasit Kongkaew', '0891110002', false);
select pg_temp.add_user('00000000-0000-4000-a000-000000000103', 'patient3@eggbuddy.test', 'Wanna Thongdee', '0891110003', false);
select pg_temp.add_user('00000000-0000-4000-a000-000000000104', 'patient4@eggbuddy.test', 'Somsri Phanit', '0891110004', false);
select pg_temp.add_user('00000000-0000-4000-a000-000000000105', 'patient5@eggbuddy.test', 'Niran Boonma', '0891110005', false);

update public.profiles set role = 'admin' where id = '00000000-0000-4000-a000-000000000001';
update public.profiles set role = 'doctor' where id in (
  '00000000-0000-4000-a000-000000000011', '00000000-0000-4000-a000-000000000012', '00000000-0000-4000-a000-000000000013');

insert into public.departments (id, name_th, name_en) values
  ('00000000-0000-4000-b000-000000000001', 'อายุรกรรม', 'Internal Medicine'),
  ('00000000-0000-4000-b000-000000000002', 'ออร์โธปิดิกส์', 'Orthopedics');

insert into public.doctors (id, profile_id, department_id, name_th, name_en, slot_minutes) values
  ('00000000-0000-4000-c000-000000000001', '00000000-0000-4000-a000-000000000011',
   '00000000-0000-4000-b000-000000000001', 'นพ.สมชาย รัตนกุล', 'Dr. Somchai Rattanakul', 15),
  ('00000000-0000-4000-c000-000000000002', '00000000-0000-4000-a000-000000000012',
   '00000000-0000-4000-b000-000000000001', 'พญ.พลอย ศิริวรรณ', 'Dr. Ploy Siriwan', 20),
  ('00000000-0000-4000-c000-000000000003', '00000000-0000-4000-a000-000000000013',
   '00000000-0000-4000-b000-000000000002', 'นพ.อนันต์ ชัยพร', 'Dr. Anan Chaiyaporn', 15);

-- Weekly hours (Bangkok time). Weekends off for everyone.
insert into public.working_hours (doctor_id, weekday, start_time, end_time)
select '00000000-0000-4000-c000-000000000001'::uuid, d, t.s, t.e
from generate_series(1, 5) d, (values ('09:00'::time, '12:00'::time), ('13:00', '16:00')) t(s, e);
insert into public.working_hours (doctor_id, weekday, start_time, end_time) values
  ('00000000-0000-4000-c000-000000000002', 1, '09:00', '12:00'),
  ('00000000-0000-4000-c000-000000000002', 2, '13:00', '17:00'),
  ('00000000-0000-4000-c000-000000000002', 3, '09:00', '12:00'),
  ('00000000-0000-4000-c000-000000000002', 4, '13:00', '17:00'),
  ('00000000-0000-4000-c000-000000000002', 5, '09:00', '12:00');
insert into public.working_hours (doctor_id, weekday, start_time, end_time)
select '00000000-0000-4000-c000-000000000003'::uuid, d, t.s, t.e
from generate_series(1, 4) d, (values ('09:00'::time, '12:00'::time), ('13:00', '15:30')) t(s, e);

-- A few bookings around today so every screen has something to show.
do $$
declare
  today date := (now() at time zone 'Asia/Bangkok')::date;
  somchai uuid := '00000000-0000-4000-c000-000000000001';
  anan uuid := '00000000-0000-4000-c000-000000000003';
  ploy uuid := '00000000-0000-4000-c000-000000000002';
  p1 uuid := '00000000-0000-4000-a000-000000000101';
  p2 uuid := '00000000-0000-4000-a000-000000000102';
  p3 uuid := '00000000-0000-4000-a000-000000000103';
  p4 uuid := '00000000-0000-4000-a000-000000000104';
  p5 uuid := '00000000-0000-4000-a000-000000000105';
begin
  -- Past visits (history)
  insert into public.appointments (doctor_id, patient_id, start_time, end_time, status, reason) values
    (somchai, p1, (today - 14 + '09:00'::time) at time zone 'Asia/Bangkok', (today - 14 + '09:15'::time) at time zone 'Asia/Bangkok', 'completed', 'Cough for 3 days'),
    (anan,    p1, (today - 27 + '10:00'::time) at time zone 'Asia/Bangkok', (today - 27 + '10:15'::time) at time zone 'Asia/Bangkok', 'no_show', 'Knee check'),
    (somchai, p2, (today - 1 + '09:15'::time) at time zone 'Asia/Bangkok', (today - 1 + '09:30'::time) at time zone 'Asia/Bangkok', 'completed', 'Blood pressure check'),
    (somchai, p3, (today - 1 + '09:45'::time) at time zone 'Asia/Bangkok', (today - 1 + '10:00'::time) at time zone 'Asia/Bangkok', 'no_show', 'Follow-up');
  -- Today for Dr. Somchai (some earlier than now, some later)
  insert into public.appointments (doctor_id, patient_id, start_time, end_time, reason) values
    (somchai, p4, (today + '09:00'::time) at time zone 'Asia/Bangkok', (today + '09:15'::time) at time zone 'Asia/Bangkok', 'Headache'),
    (somchai, p5, (today + '10:15'::time) at time zone 'Asia/Bangkok', (today + '10:30'::time) at time zone 'Asia/Bangkok', 'Stomach ache'),
    (somchai, p2, (today + '15:00'::time) at time zone 'Asia/Bangkok', (today + '15:15'::time) at time zone 'Asia/Bangkok', null);
  -- Upcoming for patient1 (Malee)
  insert into public.appointments (doctor_id, patient_id, start_time, end_time, reason) values
    (anan, p1, (today + 2 + '10:30'::time) at time zone 'Asia/Bangkok', (today + 2 + '10:45'::time) at time zone 'Asia/Bangkok', 'Knee pain when walking'),
    (ploy, p1, (today + 9 + '09:00'::time) at time zone 'Asia/Bangkok', (today + 9 + '09:20'::time) at time zone 'Asia/Bangkok', 'Diabetes follow-up');
end $$;
