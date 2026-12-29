# Setup issues (STEP 0)

Checked on 2026-12-29 in the cloud build session, on branch `feat/appointments`.

| Check | Result | What I did |
|---|---|---|
| Flutter | ✅ 3.50.1 stable | Existing 129 EggBuddy tests pass. |
| Android SDK | ❌ Not installed, and its download site (dl.google.com) is blocked by this session's network | APK builds run on GitHub Actions instead (`build-android` runs on every push to this branch). A local `flutter build apk --debug` needs the network to allow dl.google.com. |
| Linux desktop toolchain | ❌ (not needed) | Ignored: EggBuddy targets Android/iOS/web. |
| Docker | ⚠️ Installed but the daemon wasn't running | Started `dockerd` by hand. |
| Supabase CLI | ⚠️ Not installed | Installed the npm package `supabase` (CLI 3.8.0) and ran `supabase init`. |
| Local Supabase images | ⚠️ Amazon ECR refused downloads ("Data limit exceeded") | Pulled the same images from Docker Hub: `SUPABASE_INTERNAL_IMAGE_REGISTRY=docker.io supabase start -x studio,imgproxy,vector,logflare,realtime,storage-api,postgres-meta,supavisor` |
| Supabase telemetry | ⚠️ Blocked host (eu.i.posthog.com) | Harmless; set `SUPABASE_TELEMETRY_DISABLED=1`. |

## Still needed from you (Bobby)
1. **A free Supabase project** for phones to use (local Supabase only runs inside this session). Steps are in `TESTING.md`.
2. **GitHub repo secrets** `SUPABASE_URL` and `SUPABASE_ANON_KEY` so CI builds include the clinic connection. Without them the app builds fine and the appointments section says "not set up on this build".
3. **Push notifications (STEP 7):** a free Firebase project (Cloud Messaging) and, for email fallback, a free Resend account. Their keys go in Supabase Edge Function secrets, never in the app or git.
4. **Real SMS one-time codes** need a paid SMS provider (for example Twilio). Free testing uses email + password and email codes.
