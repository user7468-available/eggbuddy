# Doctor appointments: how to test

## Test logins (seed data)

All test logins use the password **`Test1234!`**. They exist only in a database loaded with `supabase/seed.sql`. Never load the seed into a real clinic.

| Role | Email | Name |
|---|---|---|
| Admin | `admin@eggbuddy.test` | Admin Nok |
| Doctor (Internal Medicine, 15 min) | `dr.somchai@eggbuddy.test` | Dr. Somchai |
| Doctor (Internal Medicine, 20 min) | `dr.ploy@eggbuddy.test` | Dr. Ploy |
| Doctor (Orthopedics, 15 min) | `dr.anan@eggbuddy.test` | Dr. Anan |
| Patient | `patient1@eggbuddy.test` … `patient5@eggbuddy.test` | Malee, Prasit, Wanna, Somsri, Niran |

Malee (patient1) already has a past no-show, a completed visit, and two upcoming visits (Dr. Anan in 2 days, Dr. Ploy in 9 days).

## Automated tests

```bash
flutter test
```

This runs the booking rules (slots, cutoff, time zone), the screens with a fake clinic (consent, booking, “time is gone”, cancel vs. call the clinic, doctor-cancelled offers, reminders, roles) and the i18n check.

The database tests need a local Supabase (next section):

```bash
psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -q -f supabase/tests/appointments_test.sql
```

```bash
psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -q -f supabase/tests/reminders_test.sql
```

Each one ends with “All … tests passed.” and rolls back, so the data stays as seeded.

There's also a live test of the app's Supabase code against the local database. Get the anon key with `supabase status`, then:

```bash
CLINIC_LIVE_URL=http://127.0.0.1:54321 CLINIC_LIVE_KEY=<anon key> flutter test test/live
```

## Local Supabase (on a computer with Docker)

```bash
supabase start
```

```bash
supabase db reset
```

`db reset` applies the migrations and the seed. Emails, such as sign-in codes, show up in Mailpit at http://127.0.0.1:54324.

To try the Edge Functions locally, put `REMINDERS_SECRET=<any text>` in `supabase/functions/.env` (git-ignored), then:

```bash
supabase functions serve --env-file supabase/functions/.env
```

## A real (free) Supabase project

1. Create a project at supabase.com (free plan, region Singapore).
2. Set up the database. **Easiest:** open `docs/appointments/setup_clinic.sql`, copy all of it, paste it into **SQL Editor → New query** and press **Run**. It's the three migrations in one file, with no test logins. **Or** use the CLI, which applies the migrations, not the seed:
   ```bash
   supabase link --project-ref <your project ref>
   ```
   ```bash
   supabase db push
   ```
3. Deploy the functions:
   ```bash
   supabase functions deploy send-reminders
   ```
   ```bash
   supabase functions deploy invite-staff
   ```
4. In the dashboard, go to **Edge Functions → Secrets** and add `REMINDERS_SECRET` (a long random text). Optionally also add `RESEND_API_KEY` + `REMINDER_EMAIL_FROM` (email reminders) and `FCM_SERVICE_ACCOUNT` (push, later).
5. In the dashboard, open the **SQL editor** and store the same secret and the project URL in Vault, so the 5-minute job can call the function:
   ```sql
   select vault.create_secret('https://<ref>.supabase.co', 'project_url');
   select vault.create_secret('<the same REMINDERS_SECRET>', 'reminders_secret');
   ```
6. Create the first admin: in **Authentication → Users**, add a user with your email and tick **Auto confirm**. Then run this in the SQL editor:
   ```sql
   update public.profiles set role = 'admin' where email = '<your email>';
   ```
   (If adding the user fails with “Please agree to the privacy notice”, first run `insert into public.staff_invites (email) values ('<your email>');`, then add the user again.)
7. In GitHub, go to **Settings → Secrets and variables → Actions** and add `SUPABASE_URL` (`https://<ref>.supabase.co`) and `SUPABASE_ANON_KEY` (Project Settings → API → anon / publishable key). The next build includes the clinic.

## Phone test steps (APK from GitHub Actions)

Use a build that has the clinic secrets, and test in Thai and English, light and black theme.

**Patient**
1. Home → **Book a doctor** → **New here? Create clinic account**. The button stays off until you tick the consent box. Tap **Privacy notice** to read it.
2. Doctors: search, tap a department chip, and check that each card shows its next free time.
3. Pick a doctor → a day → a time → add a short reason → **Confirm**. Check that My visits shows it, the Home card shows it, and My day has “Doctor visit booked”.
4. **Reschedule** to another time, then **Cancel**. Each change shows in My day.
5. Sign in as patient1 on a second phone. Both phones pick the same time, then press Confirm one after the other. The second phone shows “This time is gone”.
6. Admin → Settings: set the cutoff to 6 hours. Malee's visit in 2 days still has buttons. A visit within 6 hours shows “please call the clinic” with a call button.
7. Account button → **Delete clinic account**: you're signed out, and the visits stay for the clinic as “Deleted patient”.

**Doctor** (Clinic staff sign in)
1. **Today**: mark a visit Completed / No-show (only from 15 minutes before). **Cancel…** asks for a reason, and the patient then sees the reason and 3 new times.
2. **Hours**: change the visit length or a day's periods → Save. Overlapping periods are refused.
3. **Block time**: pick days → it shows how many bookings will be cancelled → Confirm.
4. **History**: filters and the monthly numbers.

**Admin**
1. **All bookings**: filter, open one, **Change** (move / status / cancel). It needs a reason, and the change shows in the audit list with “who, when, old → new”.
2. **Doctors**: add a doctor with an invite email. The email gets a sign-in code, and that person signs in under Clinic staff → Email code.
3. **Departments**: a department with doctors can't be deleted.
4. **Settings**: cutoff, booking window, reminders, clinic name and phone.

**Reminders**
- Book a visit for about 1 hour from now with a visit made more than 1 hour earlier. With the seed you can't do this from the app; use the SQL in `supabase/tests/reminders_test.sql` as a guide. Within 5 minutes My visits shows “Reminder: your visit is in about 1 hour.”, and an email arrives if Resend is set up. Each reminder comes once only.
