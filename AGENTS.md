# AGENTS.md

## What this is

Zero-build static PWA marketplace (Jalsa event). No package.json, no npm, no bundler, no tests, no lint, no CI. Do not introduce a toolchain unless asked.

- `index.html` — the entire app: HTML + CSS + JS in one file (~3900 lines). Sections are numbered in comments (§0 CONFIG … §21 BOOT). Read the section index at line ~725 before searching.
- `sw.js` — service worker (network-first, cache fallback)
- `manifest.webmanifest`, `icons/`, `jalsa logo.png` — PWA assets
- `supabase_schema.sql` — full schema, RLS policies, security-definer functions
- `SUPABASE_SETUP.md`, `PROJECT_STRUCTURE.md` — docs (see "Docs lag code" below)
- `RECOVERY_RUNBOOK.md` — how to restore a user whose legacy (anonymous) account lost its session; includes the one-time SQL to apply and the admin claim procedure

## Commands

Serve over HTTP (ES modules fail on `file://`):

```bash
python -m http.server 4173     # port 4173 is the convention — Supabase redirect allowlist references http://localhost:4173
# or: npx serve . -p 4173
```

There is no build, lint, typecheck, or test command. Verification = load the page in a browser and exercise the flow manually.

## Docs lag code — trust `index.html`

`SUPABASE_SETUP.md` and `PROJECT_STRUCTURE.md` still describe email OTP/magic-link auth. The working copy of `index.html` has moved to **phone + password** auth:

- **Signup** (`customerSignup`/`vendorSignup`) calls `supabase.auth.signUp()` with a synthetic email derived from the phone (`phoneToEmail()` → `p<last10digits>@jalsa.app`) plus a user-chosen password. No real email is collected. The `profiles`/`vendors` rows are upserted right after. If `signUp` returns a user with an empty `identities` array the phone already has an account — we throw "log in instead" so we never overwrite someone's profile.
- **Login** (`loginByPhone`) is `supabase.auth.signInWithPassword({ email: phoneToEmail(phone), password })` — a real credential, so it works on **any device**, not just the signup browser. Vendor login additionally verifies `profiles.is_vendor`.
- **Logout** now really calls `supabase.auth.signOut()` (the old soft-logout flag `jalsa.signed_out` is gone).
- **Legacy anonymous accounts** (created before this change, no email) are device-bound. `restoreSession()` sets `state.needsCredential` when `session.user.email` is empty; the Me screen then shows a "Set a password" banner wired to `secureLegacyAccount()`, which links the email identity first and then sets the password (Supabase rejects setting a password on an anonymous user in one call) and verifies the identity actually converted. This converts them in place without losing data.
- **Admin** signs in with a derived credential (`admin@jalsa.app`), not an anonymous session, then `jalsa_claim_admin(p_secret)` (bcrypt check) grants `admin_users`.

**Required Supabase dashboard setting:** the **Email provider must be ENABLED** and **"Confirm email" OFF** (Auto-Confirm on), otherwise `signUp` returns no session and `signInWithPassword` fails with `email_provider_disabled`. Also enable **"Allow manual linking"** so existing anonymous users can convert in place. This cannot be done from SQL.

Before editing auth, read the actual functions (`customerSignup`, `vendorSignup`, `loginByPhone`, `secureLegacyAccount`, `restoreSession`, `logout` around lines 1470–1750).

## Configuration

Everything is in the `CONFIG` object at `index.html:733` (Supabase URL/anon key, WhatsApp numbers, `PAGE_SIZE`, `ADMIN_PATH`). No `.env`. `IS_CONFIGURED` (line 742) gates a localStorage **demo mode** fallback when Supabase values are empty — auth/cart/saved flows all branch on `!supabase`. Never add the `service_role` key.

`ADMIN_PATH` (`index.html:754`, value `Adminfash`) is the secret username for the admin form (`fd.get('username') !== CONFIG.ADMIN_PATH`). The `#/admin` hash route alone is not protection. Admin sign-in signs in with a derived credential (`admin@jalsa.app` / `JalsaAdmin!` + `ADMIN_PATH`), then calls the `jalsa_claim_admin(p_secret)` RPC (security definer, bcrypt check against the `admin_secrets` table, grants `admin_users` for `auth.uid()`). That function lives only in `supabase_schema.sql` — if the SQL hasn't been run, the RPC call fails.

## Gotchas

- **Supabase JS is loaded at runtime** via dynamic `import()` from jsDelivr (`index.html:941`). App breaks without network even though the shell is cached.
- **Service worker**: `CACHE_NAME` is `jalsa-market-v9` (bump it on any shell change or clients keep stale `index.html`). It caches same-origin GETs only (never Supabase API/auth/storage) and pre-caches assets individually so a missing file can't fail install.
- **Schema changes**: `supabase_schema.sql` is run manually in the Supabase SQL Editor — there are no migrations. The legacy `jalsa_authenticate_login` / `jalsa_lookup_login` functions are dropped at the end of the schema; don't reintroduce them.
- **File has a UTF-8 BOM** and git converts LF→CRLF on checkout; don't "fix" line endings or strip the BOM as drive-by changes.
- `PROJECT_STRUCTURE.md` says "Generated automatically — do not edit by hand."

## Manual test checklist

No automated tests. After auth or RLS changes, verify: signup creates profile (+ pending vendor for vendors), **the same phone+password logs in on a second device/browser**, logout returns to the login screen, wrong password is rejected, reload while signed in restores the session, vendor dashboard still writes after logout→login, legacy anonymous accounts show the "Set a password" banner and convert cleanly, RLS blocks cross-user edits, images land in the right bucket (`vendor-logos`, `store-covers`, `product-images`).
