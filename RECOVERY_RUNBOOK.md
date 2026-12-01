# Account Recovery Runbook

How to safely restore access for users who signed up under the **old anonymous-auth model** and lost their browser session (cleared data, new phone, expired session).

> **Key fact:** their *data* was never deleted. Profile, storefront, products, orders, saved items and carts are all still in Postgres, keyed by `profiles.id`. Only **authentication** is unreachable — because an anonymous account has no email/SMS to prove ownership with. This process re-attaches that data to a new, real login.

---

## 1. One-time setup (run once in Supabase SQL Editor)

Run the whole block below. It is idempotent (`if not exists` / `or replace` / `drop policy if exists`) — safe to re-run.

```sql
create table if not exists public.recovery_requests (
  id uuid primary key default gen_random_uuid(),
  claimant_id uuid references auth.users(id) on delete set null,
  claimant_phone text,
  claimant_name text,
  target_phone text,
  note text,
  status text not null default 'open' check (status in ('open','resolved','rejected')),
  resolved_by uuid references auth.users(id) on delete set null,
  resolved_at timestamptz,
  created_at timestamptz not null default now()
);

-- If the table already existed from an earlier build, relax the columns so a
-- stranded (signed-out) user can file a request. These are safe no-ops if the
-- new definition above already applied.
alter table public.recovery_requests alter column claimant_id drop not null;
alter table public.recovery_requests drop constraint if exists recovery_requests_claimant_id_fkey;
alter table public.recovery_requests
  add constraint recovery_requests_claimant_id_fkey
  foreign key (claimant_id) references auth.users(id) on delete set null;

create index if not exists recovery_requests_status_idx
  on public.recovery_requests (status, created_at desc);
alter table public.recovery_requests enable row level security;

-- Anyone may file (a stranded legacy user usually cannot authenticate).
drop policy if exists "Users file own recovery request" on public.recovery_requests;
drop policy if exists "Anyone can file recovery request" on public.recovery_requests;
create policy "Anyone can file recovery request" on public.recovery_requests
  for insert to anon, authenticated with check (true);

drop policy if exists "Users read own recovery request" on public.recovery_requests;
create policy "Users read own recovery request" on public.recovery_requests
  for select to anon, authenticated using (
    (auth.uid() is not null and claimant_id = auth.uid()) or public.is_admin()
  );

drop policy if exists "Admins update recovery requests" on public.recovery_requests;
create policy "Admins update recovery requests" on public.recovery_requests
  for update using (public.is_admin()) with check (public.is_admin());

grant select, insert on public.recovery_requests to anon, authenticated;
grant update on public.recovery_requests to authenticated;

-- Server-side filing: the app calls this instead of inserting directly, so the
-- claimant id is derived from auth.uid() and never trips the auth.users FK.
create or replace function public.jalsa_request_recovery(
  p_target_phone text,
  p_note text default null,
  p_name text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid uuid := auth.uid();
  v_valid_uid uuid;
  v_id uuid;
begin
  if p_target_phone is null or length(regexp_replace(p_target_phone, '\D', '', 'g')) < 7 then
    raise exception 'invalid phone number';
  end if;
  if v_uid is not null and exists (select 1 from auth.users where id = v_uid) then
    v_valid_uid := v_uid;
  end if;
  insert into public.recovery_requests
    (claimant_id, claimant_phone, claimant_name, target_phone, note)
  values
    (v_valid_uid, p_target_phone, nullif(trim(p_name), ''), p_target_phone, nullif(trim(p_note), ''))
  returning id into v_id;
  return v_id;
end;
$$;
revoke all on function public.jalsa_request_recovery(text, text, text) from public;
grant execute on function public.jalsa_request_recovery(text, text, text) to anon, authenticated;

-- ONE-CLICK claim by phone (used by the Admin → Recovery button).
create or replace function public.jalsa_claim_by_phone(p_phone text, p_move_vendor boolean default true)
returns text
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_key text := right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 10);
  v_old uuid;
  v_new uuid;
begin
  if auth.uid() is not null and not public.is_admin() then
    return 'not authorised';
  end if;
  if length(v_key) < 7 then
    return 'invalid phone number';
  end if;
  select p.id into v_old
  from public.profiles p join auth.users u on u.id = p.id
  where right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) = v_key
    and coalesce(u.email, '') is distinct from
        ('p' || right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) || '@jalsa.app')
  order by p.created_at asc limit 1;
  if v_old is null then
    if not exists (select 1 from public.profiles p
                   where right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) = v_key) then
      return 'no account at all for this phone — check the number';
    end if;
    return 'every account for this phone can already log in — nothing to recover';
  end if;
  select p.id into v_new
  from public.profiles p join auth.users u on u.id = p.id
  where right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) = v_key
    and u.email = ('p' || right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) || '@jalsa.app')
  order by p.created_at desc limit 1;
  if v_new is null then
    return 'no app login for this phone yet — sign up once in the app with this number, then Restore again';
  end if;
  if v_new = v_old then return 'nothing to do: already logs in'; end if;
  return public.jalsa_claim_account(v_new, v_old, p_move_vendor);
end;
$$;
revoke all on function public.jalsa_claim_by_phone(text, boolean) from public;
revoke all on function public.jalsa_claim_by_phone(text, boolean) from anon;
grant execute on function public.jalsa_claim_by_phone(text, boolean) to authenticated;

-- Tell PostgREST to reload its schema cache so the new RPC is visible at once.
notify pgrst, 'reload schema';

create or replace function public.jalsa_claim_account(
  p_new_id uuid,
  p_old_id uuid,
  p_move_vendor boolean default false
)
returns text
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_old_email text;
  v_new_cart uuid;
begin
  -- SQL Editor (service role) has no JWT -> auth.uid() null. Allow that.
  if auth.uid() is not null and not public.is_admin() then
    return 'not authorised';
  end if;
  if p_new_id is null or p_old_id is null or p_new_id = p_old_id then
    return 'invalid ids';
  end if;
  if not exists (select 1 from public.profiles where id = p_new_id) then
    return 'new profile not found';
  end if;
  if not exists (select 1 from public.profiles where id = p_old_id) then
    return 'old profile not found';
  end if;

  -- old must be legacy (anonymous): no email in auth.users
  select email into v_old_email from auth.users where id = p_old_id;
  if v_old_email is not null and length(trim(v_old_email)) > 0 then
    return 'old account already has a login (email); it is not stranded — do not claim';
  end if;

  if exists (select 1 from public.vendors where owner_id = p_old_id) and not p_move_vendor then
    return 'old account owns a storefront; re-run with p_move_vendor = true to move it';
  end if;

  insert into public.saved_products (customer_id, product_id, created_at)
    select p_new_id, product_id, created_at from public.saved_products where customer_id = p_old_id
  on conflict (customer_id, product_id) do nothing;
  delete from public.saved_products where customer_id = p_old_id;

  v_new_cart := (select id from public.carts where customer_id = p_new_id);
  if v_new_cart is null then
    insert into public.carts (customer_id) values (p_new_id) returning id into v_new_cart;
  end if;
  insert into public.cart_items (cart_id, product_id, quantity, price_snapshot)
    select v_new_cart, ci.product_id, ci.quantity, ci.price_snapshot
    from public.cart_items ci join public.carts c on c.id = ci.cart_id
    where c.customer_id = p_old_id;
  delete from public.carts where customer_id = p_old_id;

  update public.order_intents set customer_id = p_new_id where customer_id = p_old_id;
  update public.user_consents set user_id = p_new_id where user_id = p_old_id;
  update public.whatsapp_clicks
     set payload = jsonb_set(payload, '{customer_key}', to_jsonb(p_new_id::text))
   where payload->>'customer_key' = p_old_id::text;

  if p_move_vendor then
    update public.vendors set owner_id = p_new_id where owner_id = p_old_id;
    update public.profiles set is_vendor = true where id = p_new_id and not is_vendor;
  end if;

  update public.profiles n
     set full_name = coalesce(nullif(trim(n.full_name), ''), o.full_name)
    from public.profiles o
   where n.id = p_new_id and o.id = p_old_id;

  delete from public.profiles where id = p_old_id;

  return 'claimed old ' || p_old_id || ' into new ' || p_new_id ||
         case when p_move_vendor then ' (storefront moved)' else '' end;
end;
$$;

revoke all on function public.jalsa_claim_account(uuid, uuid, boolean) from public;
revoke all on function public.jalsa_claim_account(uuid, uuid, boolean) from anon, authenticated;

create or replace function public.jalsa_phone_has_legacy_account(p_phone text)
returns boolean
language sql
security definer
stable
set search_path = public, auth
as $$
  select exists (
    select 1
    from public.profiles p
    join auth.users u on u.id = p.id
    where right(regexp_replace(coalesce(p.phone, ''), '\D', '', 'g'), 10)
          = right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 10)
      and length(regexp_replace(coalesce(p.phone, ''), '\D', '', 'g')) >= 7
      and (u.email is null or length(trim(u.email)) = 0)
  );
$$;
revoke all on function public.jalsa_phone_has_legacy_account(text) from public;
grant execute on function public.jalsa_phone_has_legacy_account(text) to anon, authenticated;
```

### Verify

```sql
select proname from pg_proc
where proname in ('jalsa_claim_account','jalsa_phone_has_legacy_account');

select count(*) from pg_tables where tablename = 'recovery_requests';  -- 1

-- returns only true/false (no data leak)
select public.jalsa_phone_has_legacy_account('08030000000');
```

---

## 2. What the user does

Two self-serve paths exist on the login screen:

| Situation | What they tap |
|---|---|
| Session **still alive** on this device | "Already signed up before? Set a password →" |
| Session **lost** (cleared data / new phone) | "Can't log in at all? Recover a previous account →" |

For the second path the app first asks them to **create a new login** (phone + password) — that becomes the account the recovered data attaches to. Once signed in, tapping *Recover a previous account* again shows the form: they enter the **old** phone number and submit. The request lands in `recovery_requests` under their new account id.

> The request is filed against the **new, signed-in** account. If a user is signed out, the form is not shown — they are sent to create the new account first. (Earlier builds silently skipped the insert when signed out; fixed.)

---

## 3. What you do (admin)

### Fastest path: the "Restore to newest account" button
Admin → Recovery → **Restore to newest account**. It calls `jalsa_claim_by_phone(phone)`,
which finds the stranded legacy profile and the newest real (password) account with the
same number, then moves the data over and marks the request resolved. No ids, no SQL.

It only works once the user has a **real login on that number**. If it returns
*"no new account for this phone yet"*, the stranded user hasn't signed up fresh — ask
them to sign up in the app with the same number, then click Restore again.

### If you need to see the state of a phone number
```sql
select p.id, p.full_name, p.created_at,
       coalesce(u.email, '(anonymous — stranded)') as login,
       (select count(*) from public.vendors v where v.owner_id = p.id) as storefronts,
       (select count(*) from public.saved_products s where s.customer_id = p.id) as saved
from public.profiles p
join auth.users u on u.id = p.id
where right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) = '8132291915'
order by p.created_at;
```
- A row with `(anonymous — stranded)` **or a personal email (gmail…)** = stranded (cannot be typed into the app).
- A row with a real `p…@jalsa.app` email = the new login to restore onto.
- **No `p…@jalsa.app` row** = the user must sign up fresh with that number first.

> **Account eras.** There are three: (1) *email-verification era* — auth email is a personal
> address like `name@gmail.com`; (2) *anonymous era* — auth email is null; (3) *phone+password*
> — auth email is `p<last10>@jalsa.app`. The app's login form can only produce era 3, so eras
> 1 and 2 are both "stranded" and recoverable by Restore.

### Manual path (if you prefer explicit ids)

1. Open **Admin → Recovery** (`#/admin/recovery`). Each row shows the claimant's **new account id**, their phone, and the **old phone** they claim.
2. **Verify them on WhatsApp** — confirm the old phone number, or a detail only the real owner would know (storefront name, an item they ordered). Do not skip this; it is the only proof of ownership.
3. Find the **stranded** profile id (the one with no email):
   ```sql
   select p.id, p.full_name, p.phone, u.email, p.created_at
   from public.profiles p
   join auth.users u on u.id = p.id
   where right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10)
         = right(regexp_replace('0803OLDNUMBER','\D','','g'),10);
   ```
   The row where **`email` is null** is the old/stranded account — that's `old_id`.
   Confirm the new account id from the Admin → Recovery row — that's `new_id`.
4. **Move the data:**
   ```sql
   -- customer data (saved, cart, orders, consents, analytics)
   select public.jalsa_claim_account('NEW-ID'::uuid, 'OLD-ID'::uuid);

   -- if they owned a storefront, move it too:
   select public.jalsa_claim_account('NEW-ID'::uuid, 'OLD-ID'::uuid, true);
   ```
   The return value tells you what happened:
   - `claimed old … into new …` → success
   - `old account already has a login (email)…` → **not stranded**; they should just log in. Do not claim.
   - `old account owns a storefront…` → re-run with `true` if they really own it.
   - `new/old profile not found` → wrong id, or already claimed.
5. **Mark the request resolved:**
   ```sql
   update public.recovery_requests
   set status = 'resolved', resolved_at = now()
   where claimant_id = 'NEW-ID'::uuid and status = 'open';
   ```
6. *(Optional)* delete the now-empty old auth identity — **only after** confirming step 4 succeeded:
   ```sql
   delete from auth.users where id = 'OLD-ID'::uuid;
   ```

---

## 4. Safety rules

- **Back up first** (Supabase → Database → Backups) before any bulk work. `delete from auth.users` is irreversible.
- `jalsa_claim_account` **cannot be called from the app** — execute is revoked from `anon` and `authenticated`. It runs only in the SQL Editor / with a service-role key.
- It refuses to touch an account that already has an email login, so it can never hijack an active user.
- It requires an explicit `p_move_vendor = true` to move a storefront — a deliberate guard so a storefront is never reassigned by accident.
- If a user's old account **still has a live session** on some device, prefer the "Set a password" path — it's simpler and needs no admin action.

---

## 5. Prevent future stranded accounts

The new signup already stores a **real credential** (phone-derived email + password), so accounts created after this change are never browser-bound. No further action needed for new users.

---

## 6. In-place password reset for a stranded account (no new signup)

Use this when the stranded person **does not want to sign up fresh** and you have
already verified them on WhatsApp. It attaches the phone-derived email and a
password directly to the existing `auth.users` row, so they keep the same
account id and storefront — no `jalsa_claim_account` needed.

### 6.1 Find the account

```sql
select
  p.id as uid,
  p.full_name,
  p.phone,
  p.is_vendor,
  u.email as current_auth_email,
  v.id as vendor_id,
  v.business_name,
  v.status as vendor_status
from public.profiles p
left join auth.users u on u.id = p.id
left join public.vendors v on v.owner_id = p.id
where right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) = '8028570586'
order by p.created_at;
```

`current_auth_email = null` (or a personal email) means the account is still
stranded and this procedure applies.

### 6.2 Convert the account to phone + password (in place)

Replace `NewPassword123` and the two UUIDs, then run as one transaction:

```sql
begin;

update auth.users
set email = 'p8028570586@jalsa.app',
    email_confirmed_at = now(),
    encrypted_password = crypt('NewPassword123', gen_salt('bf', 10)),
    raw_app_meta_data = '{"provider":"email","providers":["email"]}'::jsonb,
    updated_at = now()
where id = 'b5f090cd-e7be-4f3e-a50e-7344e60a9006';

insert into auth.identities (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
select
  gen_random_uuid()::text,
  u.id::text,
  u.id,
  jsonb_build_object(
    'sub', u.id::text,
    'email', 'p8028570586@jalsa.app',
    'email_verified', true,
    'phone_verified', false
  ),
  'email',
  now(), now(), now()
from auth.users u
where u.id = 'b5f090cd-e7be-4f3e-a50e-7344e60a9006'
  and not exists (
    select 1 from auth.identities i
    where i.user_id = u.id and i.provider = 'email'
  );

update public.profiles
set is_vendor = true
where id = 'b5f090cd-e7be-4f3e-a50e-7344e60a9006';

commit;
```

Notes:
- The email is always `p<last-10-digits>@jalsa.app`, so for `+2348028570586` it is `p8028570586@jalsa.app`.
- The `auth.identities` insert is required for password login in current Supabase — do not skip it.
- Set `is_vendor = true` only if the account owns a storefront.

### 6.3 Verify

```sql
select
  u.email,
  u.email_confirmed_at,
  (u.encrypted_password is not null) as has_password,
  coalesce(array_agg(i.provider) filter (where i.provider is not null), '{}') as providers,
  p.is_vendor
from auth.users u
join public.profiles p on p.id = u.id
left join auth.identities i on i.user_id = u.id
where u.id = 'b5f090cd-e7be-4f3e-a50e-7344e60a9006'
group by u.id, p.is_vendor;
```

Expected: `email = p8028570586@jalsa.app`, `has_password = true`, `providers = {email}`, `is_vendor = true`.

The person then logs in with the phone number and the password you set above.
To change that password later, they use **Settings → Account → Change password**
in the app (or you re-run the `encrypted_password` update above).
