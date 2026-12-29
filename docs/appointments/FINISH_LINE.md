# 🏁 Finish line: EggBuddy new feature: Doctor appointments (นัดหมอ)

Open `FINISH_LINE.html` to click through all 14 screens: EggBuddy Home + Patient 5, Doctor 4, Admin 4.
This is a **feature inside EggBuddy**, not a separate app.

## What the finished feature does
- EggBuddy's **Home** tab gets a big **"Next doctor visit"** card and a **📅 Book a doctor** button. These open a new Appointments section. There's no new tab: the 5 tabs stay as they are.
- The first time, the patient connects a **clinic account** (email + password, or a one-time code) and ticks the PDPA consent box. EggBuddy's own local sign-in is unchanged, and the rest of EggBuddy keeps working without a clinic account.
- Patients browse doctors by department, see free times for the next 30 days, and book with an optional short reason (up to 200 characters).
- Patients can reschedule or cancel until 2 hours before. After that the app shows "please call the clinic" with the clinic's phone number.
- Doctors and admins sign in with **"Clinic staff sign in"** in the same EggBuddy app and get the staff screens: Today, Hours, Block time, History / Doctors, Departments, All bookings, Settings.
- When a doctor cancels, the patient is notified and offered the next 3 free times, with one tap to rebook.
- Reminders arrive 24 h and 1 h before (push notification, with email as a fallback).
- Bookings and changes also show in **My day**. Thai/English, yolk theme with light and black modes, large text, an audit log of every change, and "delete my clinic account".

## Roles
| Role | Can do |
|---|---|
| **Patient** (EggBuddy user) | Connect a clinic account, browse and filter doctors, book, reschedule, cancel (before the cutoff), see upcoming and past visits, delete the clinic account. Sees **only their own** bookings. |
| **Doctor** | Edit weekly hours and visit length, block time, see today's list and history, mark completed / no-show, cancel with a reason. Sees **only their own** schedule and patients (name + reason only). |
| **Admin** | Add/edit doctors (email invite) and departments, see **all** bookings, override (move / change status / cancel) with a reason, edit settings, read the audit log. |

## Booking and cancel rules (as written)
- Slots come from the doctor's working hours (default 15 min each, set per doctor) minus blocked times and existing bookings.
- No double booking: enforced with a unique constraint on (doctor_id, start_time) for active bookings, not only in app code.
- Patients can cancel or reschedule up to 2 hours before the appointment (a setting the admin can change). After that, show "please call the clinic".
- Appointment status: booked → completed | no_show | cancelled_by_patient | cancelled_by_doctor | rescheduled
- When a doctor cancels, tell the patient and offer the next 3 free slots.
- Reminders 24 h and 1 h before (push notification; email as a fallback).
- All times stored in UTC and shown in Asia/Bangkok.
- Thai and English UI, large readable text.
- PDPA: store only name, phone, email and a ≤200-character reason. RLS: patient = own bookings, doctor = own schedule, admin = everything. Every change goes to audit_log (who, when, old → new). Consent at sign-up and "delete my account".

## Build steps and what "done" means
Work happens on a **new branch `feat/appointments`** made from `feat/games-v2`. `main` / v1.3.2 are not touched.

| Step | Done when |
|---|---|
| **0 · Setup check** | `flutter doctor` and the Supabase CLI have been checked. Problems are listed in `SETUP_ISSUES.md`. `env/.env.example` has `SUPABASE_URL` / `SUPABASE_ANON_KEY` placeholders (`env/.env` is already git-ignored). The current EggBuddy tests still pass. |
| **1 · Database** | `supabase/` folder with migrations for tables, constraints, RLS and audit triggers, plus seed data (2 departments, 3 doctors, 5 patients, 1 admin). RLS has been tested: a patient can't read another patient's booking, and the same slot can't be booked twice. |
| **2 · Clinic account + roles** | Home card and Book button. Connect a clinic account with consent (email + OTP). Clinic staff sign in. Each role lands on its own screens and menu. TH/EN strings added to `strings_th.dart` (the i18n test passes). |
| **3 · Patient booking** | Doctor list + filter, free-time calendar, and confirm all work against Supabase. Losing a race to the same slot shows a friendly message. A "Doctor visit booked" row appears in My day. |
| **4 · Cancel / reschedule** | Both work before the cutoff. "Please call the clinic" shows after it. Statuses, the audit log and My day are correct. Tests pass for slots, double booking and the cutoff. |
| **5 · Doctor screens** | Today, Hours, Block time and History work. Blocking or cancelling offers patients the next 3 free times. |
| **6 · Admin screens** | Doctors, Departments, All bookings (with override and audit log) and Settings work. Changing the cutoff takes effect. |
| **7 · Reminders** | An Edge Function plus a scheduled job sends 24 h / 1 h push (email fallback), each only once, and skips cancelled bookings. Tapping it opens the visit in EggBuddy. |

After every step: `flutter analyze` is clean, `flutter build apk --debug` succeeds, all EggBuddy tests pass (old + new), and the work is committed on `feat/appointments`. At the end: `TESTING.md` (phone test steps and test logins) plus `DECISIONS.md`. A demo pre-release only when you ask (tag not starting with `v`).

## My choices (please check)
- **my choice:** **no 6th tab**. The entry point is the Home card plus the Book button, and the Appointments section has its own menu. This keeps the tab bar readable (and avoids making the iPhone SE crowding from item 8 worse).
- **my choice:** **two accounts, kept separate.** EggBuddy's local sign-in stays as it is. The clinic account (Supabase) is only needed for appointments, and it's pre-filled from the EggBuddy profile where possible.
- **my choice:** doctors and admins use the **same EggBuddy app** via "Clinic staff sign in" (one codebase, as in your spec), not a separate web dashboard.
- **my choice:** reuse EggBuddy's style: yolk theme, light/black modes, `tr()` + `strings_th.dart`, Riverpod 3, base text 18+, buttons at least 56 px. Appointments get their own accent colour (rose), like every EggBuddy section.
- **Your choice (option A):** emoji are replaced by **app icons in colour circles**, the same rounded icons and section colours EggBuddy already uses in My day: mood, exercise and game rows in the Today card, a rose medical icon on the visit card and clinic sign-in, and a grey warning icon on "please call the clinic" and doctor-cancelled visits. Game stars are yolk star icons. Menus and buttons use simple theme-coloured icons, so there are **no emoji anywhere** in the feature.
- **my choice:** extra that fits EggBuddy: My day log rows (stored in English, shown in Thai/English). **No Read aloud for now**, because the narrator voice isn't finished. It can be added once the voice is fixed.
- **my choice:** patients book **up to 30 days ahead** and never in the past (admin settings). An **overlap guard** (exclusion constraint) sits on top of the unique (doctor_id, start_time) rule, so mixed visit lengths can't overlap.
- **my choice:** book / cancel / reschedule go through **database functions (RPC)**. These check the cutoff, the hours and the role, and write the audit log in the same transaction. Slot generation is a **pure Dart function** with unit tests.
- **my choice:** **reschedule** = the old booking becomes `rescheduled` and links to a new `booked` one. **Delete clinic account** removes the personal data, and past bookings stay as "Deleted patient".
- **my choice:** push via **Firebase Cloud Messaging** (free), email fallback via **Resend** (free tier), and **pg_cron** every 5 min calling the Edge Function. Each reminder is marked as sent so it never repeats.
- **my choice:** working clinic name **"Sukjai Clinic"** with fictional doctors. Easy to rename.
- ⚠️ **Keys:** the app reads `SUPABASE_URL` / `SUPABASE_ANON_KEY` from `env/.env` (EggBuddy already loads that file). CI builds write it from **GitHub repo secrets**. Nothing goes into git, and I won't ask you to paste keys in chat. Note: Supabase's *anon* key ends up inside the app by design. It's safe only because RLS protects the data, which is why the RLS tests in STEP 1 matter.
- ⚠️ **Phone OTP by SMS costs money** (it needs a provider such as Twilio). For free testing: email + password, email OTP, and Supabase test phone numbers. Real SMS can be switched on later.
- ⚠️ **Supabase project:** you'll need to create a free Supabase project (I'll write the steps). At STEP 0 I'll check whether a local Supabase can run here for development.
- ⚠️ **iPhone:** the build stays an unsigned sideloaded IPA (7-day refresh). Real push notifications on iPhone need a paid Apple Developer account, so on iPhone, reminders will be in-app and by email until then.
