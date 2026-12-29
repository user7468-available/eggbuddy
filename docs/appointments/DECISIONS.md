# Doctor appointments: decisions

Choices made while building the approved finish line (`FINISH_LINE.md`, option A).
Each one is the option I judged safest for a non-commercial app on free plans.

## Changed from finish line

| Finish line said | What was built | Why |
|---|---|---|
| Reminders by **push** (FCM), email as a fallback; tapping the push opens the visit | Server side is complete: `send-reminders` sends FCM push to any saved device token and falls back to Resend email. **The app doesn't register for push yet.** Reminders show **in the app** on the visit card (“Reminder: your visit is tomorrow”, OK to hide) and by **email** | There's no Firebase project yet, and push can't be tested without one. Adding the Firebase plugins blind would put an untested native change into a working APK. On iPhone, push also needs a paid Apple Developer account. Once a Firebase project exists, the app part is: add `firebase_messaging`, ask for notification permission, save the token to `device_tokens`, and open the visit when a push is tapped. |
| Sign-in “email + password, or a one-time code (OTP)” | Tabs **Password** and **Email code** | An SMS code costs money (it needs Twilio or a similar provider). An email code is free and works the same way. SMS can be switched on later in Supabase. |
| Doctor invite by email | Admin types an email on the doctor form. The `invite-staff` Edge Function creates the login, gives it the doctor role, links it to the doctor and emails a sign-in code | As planned. Added a server-only `staff_invites` table so invited staff skip the *patient* consent box. App metadata can't be set safely during sign-up. |
| Admin's first screen | **All bookings** | It's what an admin checks most. Doctors, Departments and Settings are one tap away. |
| (not stated) Web build | The web build (GitHub Pages) has **no clinic**: it says appointments aren't set up | `env/.env` isn't loaded on the web build, and publishing the clinic on a public page wasn't part of the plan. |

## Other decisions

- **Free times come from the database** (`free_slots`, `next_free_slots`). The same rules also exist as a pure Dart function (`generateSlots`). The app uses it to draw the full grid with taken times crossed out, and for the hours preview. Tests check the Dart rules; the SQL tests check the database rules.
- **No double booking, twice over:** a unique index on (doctor, start time) for booked visits, plus an exclusion constraint so visits of different lengths can't overlap. When two people tap the same time, the second one gets “This time is gone”, with “Choose another time”.
- **All changes go through database functions** (book, cancel, reschedule, mark, block, override). Each function checks the role, the cutoff and the hours, and writes the audit log in the same transaction. The app can't write appointments directly.
- **Audit log:** a trigger records who, when, and old → new for every insert and change. It skips reminder flags, so the log only shows real changes. An admin override saves its reason as the note.
- **Reminders are claimed before sending** (`claim_due_reminders`, `for update skip locked`), so a reminder is never sent twice, even if two runs overlap. A 1 h reminder also closes the 24 h one, so nothing arrives late. A visit booked less than 24 h ahead gets no instant “tomorrow” reminder. Cancelled and moved visits get none.
- **Schedule:** pg_cron runs every 5 minutes and calls the Edge Function through pg_net. The URL and a shared secret are read from Supabase **Vault**. Without them the job does nothing, so a fresh project is safe.
- **No npm in Edge Functions:** they call Supabase's REST and Auth endpoints with plain `fetch`, and FCM's HTTP v1 API with a signed service-account token. There's nothing to download at start-up and nothing extra to keep up to date.
- **Clinic name and phone can be read before sign-in** (`clinic_settings` is readable by anon). The sign-in screen and “please call the clinic” need them. Nothing personal is in that table.
- **Supabase key name:** the app uses `publishableKey` (`anonKey` is deprecated in supabase_flutter 2.18). The env variable stays `SUPABASE_ANON_KEY`, as in the plan.
- **Time zone:** Bangkok is UTC+7 with no daylight saving, so it's a fixed offset (no time zone database in the app). Everything is stored in UTC.
- **Delete my clinic account:** future visits are cancelled. Name, phone, email and reasons are removed, past visits stay as “Deleted patient” for the clinic's records, and the login is deleted.
- **CI:** builds add `SUPABASE_URL` / `SUPABASE_ANON_KEY` to `env/.env` only if those repo secrets exist. Without them the APK still builds, and the Appointments section says it isn't set up.
- **Live test:** `test/live/clinic_live_test.dart` runs the app's real Supabase code against a local database. It's skipped unless `CLINIC_LIVE_URL` / `CLINIC_LIVE_KEY` are set, so CI isn't affected.
