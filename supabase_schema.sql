create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  email text,
  phone text,
  is_vendor boolean default false,
  marketing_consent boolean default false,
  consent_at timestamptz,
  account_status text default 'active',
  created_at timestamptz default now()
);

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  is_active boolean default true,
  sort_order integer default 0
);

create table if not exists public.vendors (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid references auth.users(id) on delete set null,
  business_name text not null,
  slug text not null unique,
  business_category text,
  category_id uuid references public.categories(id),
  state text,
  district text,
  local_jamaat text,
  participation_type text,
  stall_number text,
  description text,
  whatsapp_number text,
  logo_path text,
  cover_path text,
  status text default 'pending',
  accepts_preorders boolean default false,
  preorder_details text,
  collection_info text,
  jalsa_availability text,
  is_featured boolean default false,
  verified_at timestamptz,
  suspended_at timestamptz,
  created_at timestamptz default now()
);

create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  starts_on timestamptz,
  ends_on timestamptz,
  is_active boolean default true,
  details jsonb default '{}'::jsonb
);

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text,
  published_at timestamptz,
  archived_at timestamptz,
  created_at timestamptz default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid references public.vendors(id) on delete cascade,
  category_id uuid references public.categories(id),
  name text not null,
  slug text,
  description text,
  price numeric(12,2) default 0,
  currency text default 'NGN',
  is_available boolean default true,
  is_preorder boolean default false,
  stock_count integer,
  created_at timestamptz default now()
);

create table if not exists public.product_images (
  id uuid primary key default gen_random_uuid(),
  product_id uuid references public.products(id) on delete cascade,
  storage_path text not null,
  sort_order integer default 0
);

create table if not exists public.saved_products (
  customer_id uuid references auth.users(id) on delete cascade,
  product_id uuid references public.products(id) on delete cascade,
  created_at timestamptz default now(),
  primary key (customer_id, product_id)
);

create table if not exists public.carts (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid unique references auth.users(id) on delete cascade,
  created_at timestamptz default now()
);

create table if not exists public.cart_items (
  id uuid primary key default gen_random_uuid(),
  cart_id uuid references public.carts(id) on delete cascade,
  product_id uuid references public.products(id) on delete cascade,
  quantity integer default 1,
  price_snapshot numeric(12,2) default 0
);

create table if not exists public.storefront_views (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid references public.vendors(id) on delete cascade,
  created_at timestamptz default now()
);

create table if not exists public.product_views (
  id uuid primary key default gen_random_uuid(),
  product_id uuid references public.products(id) on delete cascade,
  created_at timestamptz default now()
);

create table if not exists public.whatsapp_clicks (
  id uuid primary key default gen_random_uuid(),
  target_type text,
  target_id text,
  payload jsonb default '{}'::jsonb,
  created_at timestamptz default now()
);

create table if not exists public.user_consents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade,
  consent_type text,
  granted boolean,
  created_at timestamptz default now()
);

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade
);

create table if not exists public.vendor_verification_logs (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid references public.vendors(id) on delete cascade,
  action text,
  created_at timestamptz default now()
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  target_type text,
  target_id uuid,
  reason text,
  status text default 'open',
  created_at timestamptz default now()
);

create table if not exists public.platform_settings (
  key text primary key,
  value jsonb
);

alter table public.profiles enable row level security;
alter table public.vendors enable row level security;
alter table public.categories enable row level security;
alter table public.events enable row level security;
alter table public.announcements enable row level security;
alter table public.products enable row level security;
alter table public.product_images enable row level security;
alter table public.saved_products enable row level security;
alter table public.carts enable row level security;
alter table public.cart_items enable row level security;
alter table public.storefront_views enable row level security;
alter table public.product_views enable row level security;
alter table public.whatsapp_clicks enable row level security;
alter table public.user_consents enable row level security;
alter table public.reports enable row level security;

create policy "Public read approved vendors" on public.vendors
  for select using (status = 'approved');

create policy "Owner read vendor" on public.vendors
  for select using (auth.uid() = owner_id);

create policy "Owner update vendor" on public.vendors
  for update using (auth.uid() = owner_id);

create policy "Vendor create own record" on public.vendors
  for insert with check (auth.uid() = owner_id);

create policy "Public read categories" on public.categories for select using (is_active);
create policy "Public read events" on public.events for select using (is_active);
create policy "Public read announcements" on public.announcements for select using (published_at is not null);

create policy "Public read products" on public.products
  for select using (is_available and exists (
    select 1 from public.vendors v
    where v.id = vendor_id and v.status = 'approved'
  ));

create policy "Vendor manage products" on public.products
  for all using (exists (
    select 1 from public.vendors v
    where v.id = vendor_id and v.owner_id = auth.uid()
  ));

create policy "Public read product images" on public.product_images
  for select using (true);

create policy "Vendor manage product images" on public.product_images
  for all using (exists (
    select 1 from public.products p
    join public.vendors v on v.id = p.vendor_id
    where p.id = product_id and v.owner_id = auth.uid()
  ));

create policy "User read profile" on public.profiles
  for select using (auth.uid() = id);

create policy "User update profile" on public.profiles
  for update using (auth.uid() = id);

create policy "User create profile" on public.profiles
  for insert with check (auth.uid() = id);

create policy "User manage saved products" on public.saved_products
  for all using (auth.uid() = customer_id);

create policy "User manage carts" on public.carts
  for all using (auth.uid() = customer_id);

create policy "User manage cart items" on public.cart_items
  for all using (exists (
    select 1 from public.carts c
    where c.id = cart_id and c.customer_id = auth.uid()
  ));

create policy "Authenticated log consent" on public.user_consents
  for insert with check (auth.uid() = user_id);

-- ============================================================
-- ADMIN ROLE, SECURITY DEFINER & RLS POLICIES
-- ============================================================

-- Function to safely verify if the current authenticated caller is an admin
create or replace function public.is_admin()
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (
    select 1 from public.admin_users where user_id = auth.uid()
  );
$$;

revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- Enable RLS on admin-relevant tables
alter table public.admin_users enable row level security;
alter table public.vendor_verification_logs enable row level security;
alter table public.platform_settings enable row level security;

-- Policies for admin_users
create policy "Users can check own admin status" on public.admin_users
  for select using (auth.uid() = user_id);

create policy "Admins can view all admin users" on public.admin_users
  for select using (public.is_admin());

-- Admin policies for vendors
create policy "Admins can view all vendors" on public.vendors
  for select using (public.is_admin());

create policy "Admins can update all vendors" on public.vendors
  for update using (public.is_admin());

-- Admin policies for vendor verification logs
create policy "Admins can view verification logs" on public.vendor_verification_logs
  for select using (public.is_admin());

create policy "Admins can insert verification logs" on public.vendor_verification_logs
  for insert with check (public.is_admin());

-- Admin policies for products
create policy "Admins can view all products" on public.products
  for select using (public.is_admin());

create policy "Admins can update all products" on public.products
  for update using (public.is_admin());

-- Admin policies for product images
create policy "Admins can manage product images" on public.product_images
  for all using (public.is_admin());

-- Admin policies for profiles (allows admin dashboard customer counts & marketing exports)
create policy "Admins can view all profiles" on public.profiles
  for select using (public.is_admin());

-- Admin policies for reports
create policy "Admins can manage reports" on public.reports
  for all using (public.is_admin());

create policy "Authenticated can insert reports" on public.reports
  for insert with check (auth.role() = 'authenticated');

-- Admin policies for categories, events, announcements
create policy "Admins can manage categories" on public.categories
  for all using (public.is_admin());

create policy "Admins can manage events" on public.events
  for all using (public.is_admin());

create policy "Admins can manage announcements" on public.announcements
  for all using (public.is_admin());

-- Admin policies for platform settings
create policy "Admins can manage platform settings" on public.platform_settings
  for all using (public.is_admin());

create policy "Public can read platform settings" on public.platform_settings
  for select using (true);

-- Helper procedure to easily grant admin role by email (run from Supabase SQL Editor)
create or replace function public.seed_admin_by_email(p_email text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  target_user_id uuid;
begin
  select id into target_user_id from auth.users where lower(email) = lower(trim(p_email));
  if target_user_id is null then
    return 'User with email "' || p_email || '" not found in auth.users. Please sign up or log in first.';
  end if;

  insert into public.admin_users (user_id)
  values (target_user_id)
  on conflict (user_id) do nothing;

  return 'Success: ' || p_email || ' (User ID: ' || target_user_id || ') is now an Administrator.';
end;
$$;

-- Direct login authentication without sending an email OTP on sign in
create or replace function public.jalsa_authenticate_login(
  p_role text,
  p_name text,
  p_phone text
)
returns table (
  id uuid,
  full_name text,
  email text,
  phone text,
  is_vendor boolean,
  auth_token text
)
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
declare
  v_user_id uuid;
  v_email text;
  v_full_name text;
  v_phone text;
  v_is_vendor boolean;
  v_pass text;
begin
  if p_role = 'vendor' then
    select p.id, p.full_name, p.email, p.phone, coalesce(p.is_vendor, true)
    into v_user_id, v_full_name, v_email, v_phone, v_is_vendor
    from public.profiles p
    join public.vendors v on v.owner_id = p.id
    where (lower(trim(v.whatsapp_number)) = lower(trim(p_phone)) or lower(trim(p.phone)) = lower(trim(p_phone)))
      and (lower(trim(v.business_name)) = lower(trim(p_name)) or lower(trim(p.full_name)) = lower(trim(p_name)))
    limit 1;
  else
    select p.id, p.full_name, p.email, p.phone, coalesce(p.is_vendor, false)
    into v_user_id, v_full_name, v_email, v_phone, v_is_vendor
    from public.profiles p
    where lower(trim(p.phone)) = lower(trim(p_phone))
      and lower(trim(p.full_name)) = lower(trim(p_name))
    limit 1;
  end if;

  if v_user_id is null then
    return;
  end if;

  -- Deterministic password for direct password sign-in (never triggers email service)
  v_pass := 'Jalsa@' || replace(v_user_id::text, '-', '');

  -- Ensure the user has this password set in auth.users
  update auth.users
  set encrypted_password = crypt(v_pass, gen_salt('bf'))
  where auth.users.id = v_user_id;

  return query select v_user_id, v_full_name, v_email, v_phone, v_is_vendor, v_pass;
end;
$$;

revoke all on function public.jalsa_authenticate_login(text, text, text) from public;
grant execute on function public.jalsa_authenticate_login(text, text, text) to anon, authenticated;

create or replace function public.jalsa_lookup_login(
  p_role text,
  p_name text,
  p_phone text
)
returns table (
  id uuid,
  email text,
  full_name text,
  phone text,
  is_vendor boolean
)
language sql
security definer
set search_path = public
as $$
  select p.id, p.email, p.full_name, p.phone, coalesce(p.is_vendor, false)
  from public.profiles p
  where lower(trim(p.phone)) = lower(trim(p_phone))
    and (
      (p_role = 'user' and lower(trim(p.full_name)) = lower(trim(p_name)))
      or
      (p_role = 'vendor' and exists (
        select 1
        from public.vendors v
        where v.owner_id = p.id
          and lower(trim(v.business_name)) = lower(trim(p_name))
      ))
    )
  limit 1;
$$;

revoke all on function public.jalsa_lookup_login(text, text, text) from public;
grant execute on function public.jalsa_lookup_login(text, text, text) to anon, authenticated;

-- ============================================================
-- STORAGE BUCKETS & POLICIES
-- ============================================================
insert into storage.buckets (id, name, public)
values
  ('vendor-logos', 'vendor-logos', true),
  ('store-covers', 'store-covers', true),
  ('product-images', 'product-images', true)
on conflict (id) do update set public = true;

-- Public read access for images
create policy "Public view vendor-logos"
  on storage.objects for select
  using (bucket_id = 'vendor-logos');

create policy "Public view store-covers"
  on storage.objects for select
  using (bucket_id = 'store-covers');

create policy "Public view product-images"
  on storage.objects for select
  using (bucket_id = 'product-images');

-- Authenticated upload access
create policy "Authenticated upload vendor-logos"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'vendor-logos');

create policy "Authenticated upload store-covers"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'store-covers');

create policy "Authenticated upload product-images"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'product-images');

-- Authenticated update access
create policy "Authenticated update vendor-logos"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'vendor-logos');

create policy "Authenticated update store-covers"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'store-covers');

create policy "Authenticated update product-images"
  on storage.objects for update
  using (bucket_id = 'product-images');

-- ============================================================
-- ADMIN LOGIN WITHOUT EMAIL
-- The email provider is disabled in this project, so the admin
-- form signs in anonymously, then calls jalsa_claim_admin() which
-- bcrypt-verifies p_secret and grants admin_users for auth.uid().
-- To rotate the password: edit the seed below and re-run it.
-- ============================================================
create table if not exists public.admin_secrets (
  id boolean primary key default true check (id),
  secret_hash text not null
);

alter table public.admin_secrets enable row level security;
revoke all on table public.admin_secrets from anon, authenticated;

set search_path to public, extensions, auth;

insert into public.admin_secrets (id, secret_hash)
values (true, crypt('p@$$worD', gen_salt('bf')))
on conflict (id) do update set secret_hash = excluded.secret_hash;

create or replace function public.jalsa_claim_admin(p_secret text)
returns boolean
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
declare
  v_hash text;
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    return false;
  end if;

  select secret_hash into v_hash from public.admin_secrets where id = true;
  if v_hash is null or crypt(p_secret, v_hash) is distinct from v_hash then
    return false;
  end if;

  insert into public.profiles (id, full_name, is_vendor)
  values (v_uid, 'Administrator', false)
  on conflict (id) do nothing;

  insert into public.admin_users (user_id)
  values (v_uid)
  on conflict (user_id) do nothing;

  return true;
end;
$$;

revoke all on function public.jalsa_claim_admin(text) from public;
grant execute on function public.jalsa_claim_admin(text) to anon, authenticated;

-- ============================================================
-- CATEGORY DISCOVERY UPGRADE
-- Run this block once in the Supabase SQL Editor. It is idempotent:
-- re-running will not duplicate categories or overwrite existing
-- category links that are already set.
-- ============================================================

-- 1. Seed the canonical categories used by the marketplace.
insert into public.categories (name, slug, sort_order, is_active) values
  ('Food & Snacks',        'food-snacks',        10, true),
  ('Fashion',              'fashion',            20, true),
  ('Books',                'books',              30, true),
  ('Beauty',               'beauty',             40, true),
  ('Electronics',          'electronics',        50, true),
  ('Accessories',          'accessories',        60, true),
  ('Shoes',                'shoes',              70, true),
  ('Perfumes',             'perfumes',           80, true),
  ('Islamic Products',     'islamic-products',   90, true),
  ('Home & Lifestyle',     'home-lifestyle',    100, true),
  ('Phones & Accessories', 'phones-accessories', 110, true),
  ('Gifts',                'gifts',             120, true),
  ('Groceries',            'groceries',         130, true),
  ('Services',             'services',          140, true),
  ('Baby & Kids',          'baby-kids',         150, true),
  ('Sports & Fitness',     'sports-fitness',    160, true),
  ('Art & Crafts',         'art-crafts',        170, true),
  ('Other',                'other',             180, true),
  ('Fabrics & Textiles',   'fabrics-textiles',   190, true),
  ('Jewelry & Watches',    'jewelry-watches',    200, true),
  ('Stationery',           'stationery',         210, true),
  ('Toys & Games',         'toys-games',         220, true)
on conflict (slug) do nothing;

-- 2. Backfill vendors that only have the legacy text category.
update public.vendors v
set category_id = c.id
from public.categories c
where v.category_id is null
  and v.business_category is not null
  and (lower(v.business_category) = lower(c.name) or lower(v.business_category) = lower(c.slug));

-- 3. Keep the legacy text column in sync for anything linked by id.
update public.vendors v
set business_category = c.name
from public.categories c
where v.category_id = c.id
  and (v.business_category is null or v.business_category <> c.name);

-- 4. Products inherit their vendor's category when they have none.
update public.products p
set category_id = v.category_id
from public.vendors v
where p.vendor_id = v.id
  and p.category_id is null
  and v.category_id is not null;

-- 5. Indexes for the browse-by-category queries.
create index if not exists vendors_status_category_idx on public.vendors (status, category_id);
create index if not exists vendors_featured_idx on public.vendors (is_featured, created_at desc);
create index if not exists products_vendor_category_idx on public.products (vendor_id, category_id);
create index if not exists products_category_created_idx on public.products (category_id, created_at desc);

-- 6. Vendor counts per category (used for chip counts on Home/Explore).
create or replace function public.jalsa_vendor_counts()
returns table (category_id uuid, vendor_count bigint)
language sql
security definer
stable
set search_path = public
as $$
  select v.category_id, count(*)::bigint
  from public.vendors v
  where v.status = 'approved' and v.category_id is not null
  group by v.category_id;
$$;

revoke all on function public.jalsa_vendor_counts() from public;
grant execute on function public.jalsa_vendor_counts() to anon, authenticated;

-- 7. Discovery feed: at most p_per_vendor products per vendor so one store
--    cannot flood the home/explore grids. Returns product ids in display order.
create or replace function public.jalsa_discover_products(
  p_per_vendor integer default 1,
  p_limit integer default 12,
  p_category_id uuid default null,
  p_search text default null
)
returns table (product_id uuid, sort_at timestamptz)
language sql
security definer
stable
set search_path = public
as $$
  select ranked.id, ranked.created_at
  from (
    select p.id, p.created_at,
           row_number() over (partition by p.vendor_id order by p.created_at desc) as rn
    from public.products p
    join public.vendors v on v.id = p.vendor_id
    where v.status = 'approved'
      and p.is_available
      and (p_category_id is null or p.category_id = p_category_id)
      and (p_search is null or p_search = '' or p.name ilike '%' || p_search || '%')
  ) ranked
  where ranked.rn <= greatest(p_per_vendor, 1)
  order by ranked.created_at desc
  limit greatest(p_limit, 1);
$$;

revoke all on function public.jalsa_discover_products(integer, integer, uuid, text) from public;
grant execute on function public.jalsa_discover_products(integer, integer, uuid, text) to anon, authenticated;

-- ============================================================
-- WHATSAPP ORDER TRACKING UPGRADE
-- ------------------------------------------------------------
-- Orders are completed on WhatsApp, so this records the handoff
-- (an "order request") and lets the vendor confirm or cancel it
-- in their dashboard. Only confirmed rows count as a sale.
-- Safe to run on its own; does not touch existing data.
-- ============================================================

-- 1. Let the public log lightweight analytics events. RLS is
--    enabled on these tables but previously had no INSERT policy.
drop policy if exists "Anyone can log storefront view" on public.storefront_views;
create policy "Anyone can log storefront view" on public.storefront_views
  for insert with check (true);

drop policy if exists "Anyone can log product view" on public.product_views;
create policy "Anyone can log product view" on public.product_views
  for insert with check (true);

drop policy if exists "Anyone can log whatsapp click" on public.whatsapp_clicks;
create policy "Anyone can log whatsapp click" on public.whatsapp_clicks
  for insert with check (true);

-- 2. Vendors can read their own analytics, admins can read all.
drop policy if exists "Vendors read own storefront views" on public.storefront_views;
create policy "Vendors read own storefront views" on public.storefront_views
  for select using (exists (
    select 1 from public.vendors v
    where v.id = vendor_id and v.owner_id = auth.uid()
  ));

drop policy if exists "Vendors read own product views" on public.product_views;
create policy "Vendors read own product views" on public.product_views
  for select using (exists (
    select 1 from public.products p
    join public.vendors v on v.id = p.vendor_id
    where p.id = product_id and v.owner_id = auth.uid()
  ));

drop policy if exists "Vendors read own whatsapp clicks" on public.whatsapp_clicks;
create policy "Vendors read own whatsapp clicks" on public.whatsapp_clicks
  for select using (exists (
    select 1 from public.vendors v
    where v.id::text = target_id and v.owner_id = auth.uid()
  ));

drop policy if exists "Admins read storefront views" on public.storefront_views;
create policy "Admins read storefront views" on public.storefront_views
  for select using (public.is_admin());

drop policy if exists "Admins read product views" on public.product_views;
create policy "Admins read product views" on public.product_views
  for select using (public.is_admin());

drop policy if exists "Admins read whatsapp clicks" on public.whatsapp_clicks;
create policy "Admins read whatsapp clicks" on public.whatsapp_clicks
  for select using (public.is_admin());

-- 3. Order handoff table. One row per WhatsApp checkout request.
create table if not exists public.order_intents (
  id uuid primary key default gen_random_uuid(),
  order_code text not null,
  vendor_id uuid not null references public.vendors(id) on delete cascade,
  customer_id uuid references auth.users(id) on delete set null,
  customer_key text not null,
  customer_name text,
  customer_phone text,
  items jsonb not null default '[]'::jsonb,
  item_count integer not null default 0,
  subtotal numeric(12,2) not null default 0,
  status text not null default 'initiated'
    check (status in ('initiated', 'confirmed', 'cancelled')),
  source text not null default 'whatsapp',
  created_at timestamptz not null default now(),
  confirmed_at timestamptz
);

create index if not exists order_intents_vendor_idx
  on public.order_intents (vendor_id, created_at desc);
create index if not exists order_intents_customer_idx
  on public.order_intents (customer_key);
create index if not exists order_intents_status_idx
  on public.order_intents (status);

alter table public.order_intents enable row level security;

drop policy if exists "Anyone can log order intent" on public.order_intents;
create policy "Anyone can log order intent" on public.order_intents
  for insert with check (true);

drop policy if exists "Vendors read own order intents" on public.order_intents;
create policy "Vendors read own order intents" on public.order_intents
  for select using (exists (
    select 1 from public.vendors v
    where v.id = vendor_id and v.owner_id = auth.uid()
  ));

drop policy if exists "Vendors update own order intents" on public.order_intents;
create policy "Vendors update own order intents" on public.order_intents
  for update using (exists (
    select 1 from public.vendors v
    where v.id = vendor_id and v.owner_id = auth.uid()
  )) with check (exists (
    select 1 from public.vendors v
    where v.id = vendor_id and v.owner_id = auth.uid()
  ));

drop policy if exists "Admins manage order intents" on public.order_intents;
create policy "Admins manage order intents" on public.order_intents
  for all using (public.is_admin()) with check (public.is_admin());

grant select, insert, update on public.order_intents to anon, authenticated;

-- 4. Exact per-vendor stats for the vendor dashboard.
create or replace function public.jalsa_vendor_stats()
returns jsonb
language sql
security definer
stable
set search_path = public
as $$
  with me as (
    select id from public.vendors where owner_id = auth.uid() limit 1
  )
  select jsonb_build_object(
    'storefront_views', (
      select count(*) from public.storefront_views
      where vendor_id = (select id from me)
    ),
    'product_views', (
      select count(*) from public.product_views pv
      join public.products p on p.id = pv.product_id
      where p.vendor_id = (select id from me)
    ),
    'whatsapp_clicks', (
      select count(*) from public.whatsapp_clicks
      where target_type = 'storefront_contact'
        and target_id = (select id::text from me)
    ),
    'order_requests', (
      select count(*) from public.order_intents
      where vendor_id = (select id from me)
    ),
    'confirmed_orders', (
      select count(*) from public.order_intents
      where vendor_id = (select id from me) and status = 'confirmed'
    ),
    'unique_customers', (
      select count(distinct coalesce(customer_key, customer_phone, id::text))
      from public.order_intents
      where vendor_id = (select id from me) and status <> 'cancelled'
    ),
    'confirmed_revenue', (
      select coalesce(sum(subtotal), 0) from public.order_intents
      where vendor_id = (select id from me) and status = 'confirmed'
    )
  );
$$;

revoke all on function public.jalsa_vendor_stats() from public;
revoke all on function public.jalsa_vendor_stats() from anon;
grant execute on function public.jalsa_vendor_stats() to authenticated;

-- 5. Admin view: orders + unique customers per vendor.
create or replace function public.jalsa_admin_vendor_orders()
returns table (
  vendor_id uuid,
  business_name text,
  order_requests bigint,
  confirmed_orders bigint,
  unique_customers bigint,
  confirmed_revenue numeric
)
language sql
security definer
stable
set search_path = public
as $$
  select v.id,
         v.business_name,
         count(o.id) as order_requests,
         count(o.id) filter (where o.status = 'confirmed') as confirmed_orders,
         count(distinct coalesce(o.customer_key, o.customer_phone, o.id::text))
           filter (where o.status <> 'cancelled') as unique_customers,
         coalesce(sum(o.subtotal) filter (where o.status = 'confirmed'), 0) as confirmed_revenue
  from public.vendors v
  left join public.order_intents o on o.vendor_id = v.id
  where public.is_admin()
  group by v.id, v.business_name
  order by count(o.id) desc, v.business_name;
$$;

revoke all on function public.jalsa_admin_vendor_orders() from public;
revoke all on function public.jalsa_admin_vendor_orders() from anon;
grant execute on function public.jalsa_admin_vendor_orders() to authenticated;

-- ============================================================
-- ANTI-JUNK / ACCOUNT-SAFETY HARDENING (safe for existing data)
-- ------------------------------------------------------------
-- * constraints are added NOT VALID: they are enforced on all NEW
--   writes but existing rows are not retroactively rejected.
-- * run the AUDIT queries first; then (optionally) VALIDATE CONSTRAINT.
-- * paired with app-side validation in index.html. Re-runnable.
-- * NOTE: requires a letter/digit in a name -> blocks punctuation-only
--   junk like '.....'. It does NOT block a *valid* phone such as
--   08012345678; junk is stopped via name + validation + moderation.
-- ============================================================

-- ---- profiles -------------------------------------------------
alter table public.profiles alter column account_status set default 'active';
alter table public.profiles drop constraint if exists profiles_account_status_ok;
alter table public.profiles add constraint profiles_account_status_ok check (
  account_status is not null
  and account_status in ('active', 'pending', 'blocked', 'suspended', 'banned')
) not valid;

alter table public.profiles drop constraint if exists profiles_full_name_ok;
alter table public.profiles add constraint profiles_full_name_ok check (
  full_name is not null
  and length(trim(full_name)) >= 1
  and trim(full_name) ~ '[[:alnum:]]'                         -- requires a letter/digit; '.....' rejected
) not valid;

alter table public.profiles drop constraint if exists profiles_phone_ok;
alter table public.profiles add constraint profiles_phone_ok check (
  phone is null                                                       -- phoneless profile is harmless...
  or length(regexp_replace(phone, '\D', '', 'g')) between 7 and 15    -- ...but if present, must be 7-15 digits
) not valid;
-- NOTE: phone PRESENCE is enforced app-side + in `User create profile`, NOT at table level,
--       so `jalsa_claim_admin` (admin seeding, inserts a phoneless profile) keeps working.

-- normalise trivial whitespace on existing names (safe); does NOT invent data
update public.profiles
  set full_name = trim(regexp_replace(full_name, '\s+', ' ', 'g'))
  where full_name is not null and full_name <> trim(regexp_replace(full_name, '\s+', ' ', 'g'));

-- ---- vendors --------------------------------------------------
alter table public.vendors drop constraint if exists vendors_business_name_ok;
alter table public.vendors add constraint vendors_business_name_ok check (
  business_name is not null
  and length(trim(business_name)) >= 1
  and trim(business_name) ~ '[[:alnum:]]'
) not valid;

-- ---- AUDIT (read-only; run before VALIDATE CONSTRAINT) --------
--   select id, full_name, phone, account_status from public.profiles
--    where full_name is null or trim(full_name)='' or trim(full_name) !~ '[[:alnum:]]'
--       or phone is null or length(regexp_replace(coalesce(phone,''),'\D','','g')) not between 7 and 15
--       or account_status is null or account_status not in ('active','pending','blocked','suspended','banned');
--   select trim(lower(full_name)) as name, count(*) from public.profiles
--    group by 1 having count(*) > 1 order by 2 desc;                                                   -- dup names
--   select regexp_replace(coalesce(phone,''),'\D','','g') d, count(*) from public.profiles
--    group by 1 having count(*) > 1 order by 2 desc;                                                    -- dup phones
--   select id, business_name from public.vendors where business_name is null or trim(business_name)='' or trim(business_name) !~ '[[:alnum:]]';
--   -- then e.g.:
--   -- alter table public.profiles validate constraint profiles_full_name_ok;
--   -- alter table public.profiles validate constraint profiles_phone_ok;
--   -- alter table public.profiles validate constraint profiles_account_status_ok;
--   -- alter table public.vendors   validate constraint vendors_business_name_ok;
--
-- OPTIONAL (only if audit shows no duplicates; protects the name+phone login model):
--   create unique index if not exists profiles_phone_unique
--     on public.profiles ( (right(regexp_replace(phone, '\D', '', 'g'), 10)) );   -- last-10 key, NG-aware

-- ---- privileged-column protection ----------------------------
-- owners/users may edit their own rows but not self-escalate / self-unblock.
create or replace function public.guard_profiles_privileged() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    if new.id is distinct from old.id
       or new.account_status is distinct from old.account_status then
      raise exception 'not allowed to change protected profile fields';
    end if;
  end if;
  return new;
end; $$;

drop trigger if exists guard_profiles_privileged on public.profiles;
create trigger guard_profiles_privileged
  before update on public.profiles
  for each row execute function public.guard_profiles_privileged();

create or replace function public.guard_vendor_privileged() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    if new.id is distinct from old.id
       or new.owner_id is distinct from old.owner_id
       or new.status is distinct from old.status          -- admin-only approval (you approve vendors)
       or new.is_featured is distinct from old.is_featured
       or new.verified_at is distinct from old.verified_at
       or new.suspended_at is distinct from old.suspended_at then
      raise exception 'not allowed to change protected vendor fields';
    end if;
  end if;
  return new;
end; $$;

drop trigger if exists guard_vendor_privileged on public.vendors;
create trigger guard_vendor_privileged
  before update on public.vendors
  for each row execute function public.guard_vendor_privileged();

-- ---- RLS hardening -------------------------------------------
-- profiles: own row; trigger blocks self-escalation; admins may update.
drop policy if exists "User update profile" on public.profiles;
create policy "User update profile" on public.profiles
  for update using (auth.uid() = id) with check (auth.uid() = id);

drop policy if exists "Admins can update all profiles" on public.profiles;
create policy "Admins can update all profiles" on public.profiles
  for update using (public.is_admin()) with check (public.is_admin());

-- profiles INSERT already `auth.uid()=id`; add safe-content checks.
drop policy if exists "User create profile" on public.profiles;
create policy "User create profile" on public.profiles
  for insert with check (
    auth.uid() = id
    and account_status = 'active'
    and full_name is not null and length(trim(full_name)) >= 1 and trim(full_name) ~ '[[:alnum:]]'
    and (phone is null or length(regexp_replace(phone, '\D', '', 'g')) between 7 and 15)
  );
-- NOTE: phone PRESENCE required by the app + name+phone login, not by RLS,
--       so `jalsa_claim_admin` (security definer; inserts phoneless admin profile) is unaffected.

-- vendors: owner can edit own content; cannot self-approve; admins (you) approve.
drop policy if exists "Owner update vendor" on public.vendors;
create policy "Owner update vendor" on public.vendors
  for update using (auth.uid() = owner_id) with check (auth.uid() = owner_id);

drop policy if exists "Vendor create own record" on public.vendors;
create policy "Vendor create own record" on public.vendors
  for insert with check (
    auth.uid() = owner_id
    and status = 'pending'                         -- starts pending; admin approves
    and is_featured = false
    and verified_at is null
    and suspended_at is null
    and business_name is not null and length(trim(business_name)) >= 1 and trim(business_name) ~ '[[:alnum:]]'
  );

-- keep "Admins can update all vendors" (is_admin) for approve/suspend; trigger exempts admins.

-- order intents: only signed-in customers, valid status/source, sane sizes, approved vendor.
drop policy if exists "Anyone can log order intent" on public.order_intents;
create policy "Customers can log order intent" on public.order_intents
  for insert with check (
    auth.role() = 'authenticated'
    and (customer_id is null or customer_id = auth.uid())
    and status = 'initiated'
    and source = 'whatsapp'
    and subtotal >= 0
    and item_count >= 0
    and length(coalesce(order_code, '')) between 1 and 64
    and length(coalesce(customer_name, '')) <= 120
    and length(coalesce(customer_phone, '')) <= 32
    and length(coalesce(customer_key, '')) <= 128
    and exists (select 1 from public.vendors v where v.id = vendor_id and v.status = 'approved')
  );
revoke insert on public.order_intents from anon;   -- ordering requires a signed-in (anonymous-auth) user

-- ---- remove unused, dangerous security-definer RPCs ----------
-- The app calls NONE of these; they are legacy email-OTP-era helpers.
-- `jalsa_authenticate_login` (security definer, granted anon) cross-user matches,
-- SETS a known deterministic password and RETURNS it; `jalsa_lookup_login`
-- (security definer, granted anon) leaks id/email/name/phone cross-user.
-- NOTE: admin seeding is intentionally LEFT UNTOUCHED
--       (`seed_admin_by_email`, `jalsa_claim_admin`, `admin_secrets`, `ADMIN_PATH`).
drop function if exists public.jalsa_authenticate_login(text, text, text);
drop function if exists public.jalsa_lookup_login(text, text, text);

-- ---- PII scrub on customer removal (order_intents keeps text copies) ----
-- order_intents.customer_id -> set null, but customer_name/customer_phone/customer_key remain.
-- Recommended after deleting a user (or for the junk customer below): scrub PII first.
--   delete from public.order_intents where customer_id = :uid or customer_key = :uid::text;


-- ============================================================
-- ONE-TIME PURGE: junk customer  name = '.....'  phone = '08012345678'
-- ------------------------------------------------------------
-- This is a *runbook*, COMMENTED OUT. It does NOT run when this file
-- is applied. Run it manually against PRODUCTION with service-role
-- (Supabase SQL Editor / a one-off server script; NEVER from the app;
-- never add service_role to CONFIG). Back up first. The app cannot
-- delete a user (no profiles DELETE policy; cannot delete auth.users).
-- NOTE: in production this row has is_vendor = true. A `vendors` row may exist
-- for it (pending/approved) + products; `vendors.owner_id -> SET NULL`, so
-- DELETE the vendor row first or it (and its products) would be orphaned.
-- Replace :uid with the profiles.id. Wrapped in a transaction.
--
-- 0) find it (read-only). name is literally '.....'; match phone last-10.
--    select id, full_name, phone, email, is_vendor, account_status, created_at
--    from public.profiles
--    where full_name = '.....'
--       or right(regexp_replace(coalesce(phone,''), '\D','','g'), 10) = '8012345678';
--    -- 08012345678 -> digits '08012345678' -> last-10 '8012345678'; +2348012345678 also matches.
--    -- then:  \set uid '<the-id>'
--
-- 1) inspect linked rows (read-only).
--    select * from public.order_intents where customer_id = :uid or customer_key = :uid::text
--      or right(regexp_replace(coalesce(customer_phone,''),'\D','','g'),10) = '8012345678';
--    select * from public.saved_products where customer_id = :uid;
--    select * from public.carts where customer_id = :uid;
--    select * from public.user_consents where user_id = :uid;
--    select * from public.admin_users where user_id = :uid;                 -- expect none (customer)
--    select id, owner_id, business_name, status from public.vendors where owner_id = :uid;  -- expect none
--    select * from public.whatsapp_clicks where payload->>'customer_key' = :uid::text;
--
-- 2) purge. order_intents has NO FK to profiles + keeps PII copies -> scrub first.
--    NOTE: this user has is_vendor=true. If a vendors row references this user it
--    would be SET NULL (not cascade) and its products would survive -> DELETE
--    the vendor row first (cascades products/product_images/order_intents-vendor).
--
-- begin;
--   delete from public.order_intents
--    where customer_id = :uid or customer_key = :uid::text
--       or right(regexp_replace(coalesce(customer_phone,''),'\D','','g'),10) = '8012345678';
--   delete from public.saved_products where customer_id = :uid;
--   delete from public.carts where customer_id = :uid;            -- cascades cart_items
--   delete from public.user_consents where user_id = :uid;
--   delete from public.admin_users where user_id = :uid;          -- no-op for a customer
--   delete from public.vendors where owner_id = :uid;             -- REQUIRED if is_vendor=true; cascades products; else SET NULL
--   delete from public.profiles where id = :uid;                  -- service-role only (no RLS delete policy)
--   delete from public.whatsapp_clicks where payload->>'customer_key' = :uid::text;  -- optional PII scrub
-- commit;
--
-- 3) delete the auth identity (removes auth.users + sessions/refresh tokens; cascades again).
--    PREFERRED:  supabase.auth.admin.deleteUser(:uid)   -- service-role admin API / Dashboard
--    (or, in SQL editor as service role, AFTER step 2:  delete from auth.users where id = :uid;)
--    FK order matters: vendors.owner_id -> set null; order_intents.customer_id -> set null;
--    everything else -> cascade. Delete vendors + scrub order_intents BEFORE deleting auth.users.
--
-- 4) verify.   select * from public.profiles where id = :uid;                                  -- 0 rows
--              select * from auth.users where id = :uid;                                       -- 0 rows
--              select * from public.order_intents where customer_id = :uid or customer_key=:uid::text
--                or right(regexp_replace(coalesce(customer_phone,''),'\D','','g'),10)='8012345678'; -- 0 rows
--              select * from public.vendors where owner_id is null;                            -- no orphans created
--
-- 5) on that customer's own device, clear app data (localStorage jalsa.*, sb-*-auth-token,
--    sessionStorage jalsa.pending.signup); a stale anonymous token then fails -> guest mode.
--    Server-side removal alone does not clear their browser.

-- ============================================================
-- CROSS-DEVICE LOGIN (phone + password credentials)
-- ------------------------------------------------------------
-- The app no longer uses anonymous sessions. Accounts are created with
-- supabase.auth.signUp() using a synthetic email derived from the user's
-- phone (p<last10digits>@jalsa.app) plus a password. Login therefore works on
-- ANY device, not just the browser that signed up.
--
-- Required dashboard setting (cannot be done from SQL):
--   Authentication > Providers > Email  ->  ENABLE the Email provider
--   Authentication > Providers > Email  ->  turn OFF "Confirm email" / "Auto Confirm" ON
--   (Disable "Confirm email" so signUp returns a session immediately.)
--
-- To let EXISTING anonymous users convert in place ("Set a password"), also:
--   Authentication > Providers/Configuration -> enable "Allow manual linking"
-- Conversion links the email identity first, then sets the password, and only
-- applies immediately while "Confirm email" is OFF.
--
-- Nothing below changes data: it only relaxes checks that assumed every
-- account was the admin's phoneless identity or a name+phone record.
-- ============================================================

-- The password/email columns live on auth.users (managed by Supabase Auth);
-- profiles is untouched by credential changes, so name+phone stay as-is. The
-- admin profile ('Administrator', phoneless) is created by the security-definer
-- `jalsa_claim_admin`, which bypasses the profiles INSERT junk policy, so no
-- change is needed there.

-- Index for phone-based dedupe / lookup. The synthetic email is the real login
-- key; this is a plain (non-unique) index so existing data never breaks.
-- Uncomment the UNIQUE variant only after de-duplicating existing rows.
create index if not exists profiles_phone_key_idx
  on public.profiles ( (right(regexp_replace(coalesce(phone, ''), '\D', '', 'g'), 10)) );

-- ============================================================
-- DUPLICATE-PHONE RUNBOOK (WHY IT MATTERS)
-- ------------------------------------------------------------
-- Login uses p<last10digits>@jalsa.app, so two profiles sharing a phone map to
-- ONE email, and Supabase allows only one account per email. Only one of them
-- can get cross-device login; the other cannot be converted. Customers who
-- never set a password are NOT affected (they keep using their own device).
--
-- ⚠ A "set a password" on a duplicate may auto-link via Supabase's automatic
--   email linking and CAN'T be undone from the app. Review duplicates first.
--
-- 1) SEE every collision + which profile each side is (read-only):
--   select
--     right(regexp_replace(coalesce(phone,''),'\D','','g'),10) as phone_key,
--     p.id, p.full_name, p.is_vendor, p.account_status, p.created_at,
--     (select count(*) from public.vendors v where v.owner_id = p.id)              as vendor_rows,
--     (select count(*) from public.saved_products s where s.customer_id = p.id)    as saved,
--     (select count(*) from public.carts c where c.customer_id = p.id)             as carts,
--     (select count(*) from public.order_intents o where o.customer_id = p.id
--        or o.customer_key = p.id::text)                                           as orders
--   from public.profiles p
--   where right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) in (
--     select right(regexp_replace(coalesce(phone,''),'\D','','g'),10)
--     from public.profiles where phone is not null
--     group by 1 having count(*) > 1
--   )
--   order by phone_key, p.created_at;
--
-- 2) PICK ONE profile per phone to be the "keeper" (usually the vendor, or the
--    one with the most orders / oldest). The others are "dupes".
--
-- 3) MERGE dupes into the keeper using the helper below (service-role SQL
--    Editor, back up first). It moves saved products, cart items, order history,
--    consents and whatsapp-click keys, then deletes the dupe PROFILE.
--    It REFUSES if the dupe owns a vendor storefront (you must decide that).
--      select public.jalsa_merge_profiles(
--        'KEEPER-UUID'::uuid, 'DUPE-UUID'::uuid);
--    Then (service role) drop the dupe's auth identity + sessions:
--      delete from auth.users where id = 'DUPE-UUID'::uuid;
--
-- 3b) If the DUPE owns a vendor row (two storefronts on one phone), decide first:
--    -- same shop signed up twice -> keep one, delete the other storefront:
--    delete from public.vendors where owner_id = 'DUPE-UUID'::uuid;   -- cascades products
--    -- two DIFFERENT real businesses sharing a phone -> can't share one login;
--    --   change one account's phone to a different number, then merge/log in.
--    -- or move the surviving storefront to the keeper:
--    update public.vendors set owner_id = 'KEEPER-UUID'::uuid where owner_id = 'DUPE-UUID'::uuid;
--
-- 4) After cleanup the remaining profile can "Set a password" cleanly and log in
--    from any device. The owner of a deleted/merged dupe keeps their data but
--    must sign in on the SAME device as before (or be told to re-signup).
-- ============================================================

-- Helper: merge one profile into another (dupe -> keeper). SECURITY DEFINER so
-- it can cross RLS; NOT granted to app roles, run it only from the SQL Editor.
create or replace function public.jalsa_merge_profiles(p_keeper uuid, p_dupe uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_keeper_cart uuid;
begin
  if p_keeper is null or p_dupe is null then
    return 'keeper and dupe ids are required';
  end if;
  if p_keeper = p_dupe then
    return 'keeper and dupe are the same id';
  end if;
  if not exists (select 1 from public.profiles where id = p_keeper) then
    return 'keeper profile not found';
  end if;
  if not exists (select 1 from public.profiles where id = p_dupe) then
    return 'dupe profile not found (already merged?)';
  end if;
  if exists (select 1 from public.vendors where owner_id = p_dupe) then
    return 'dupe owns a vendor storefront; handle it explicitly first (step 3b)';
  end if;

  -- saved products (PK is customer_id+product_id -> ignore overlaps)
  insert into public.saved_products (customer_id, product_id, created_at)
    select p_keeper, product_id, created_at
    from public.saved_products where customer_id = p_dupe
  on conflict (customer_id, product_id) do nothing;
  delete from public.saved_products where customer_id = p_dupe;

  -- cart items -> keeper cart (create it if needed)
  v_keeper_cart := (select id from public.carts where customer_id = p_keeper);
  if v_keeper_cart is null then
    insert into public.carts (customer_id) values (p_keeper) returning id into v_keeper_cart;
  end if;
  insert into public.cart_items (cart_id, product_id, quantity, price_snapshot)
    select v_keeper_cart, ci.product_id, ci.quantity, ci.price_snapshot
    from public.cart_items ci
    join public.carts c on c.id = ci.cart_id
    where c.customer_id = p_dupe;
  delete from public.carts where customer_id = p_dupe;   -- cascades cart_items

  -- order history, consents, analytics keys
  update public.order_intents set customer_id = p_keeper where customer_id = p_dupe;
  update public.user_consents set user_id = p_keeper where user_id = p_dupe;
  update public.whatsapp_clicks
     set payload = jsonb_set(payload, '{customer_key}', to_jsonb(p_keeper::text))
   where payload->>'customer_key' = p_dupe::text;

  -- keep the vendor flag if the dupe had it but owned no storefront row
  if exists (select 1 from public.profiles where id = p_dupe and is_vendor)
     and not exists (select 1 from public.profiles where id = p_keeper and is_vendor) then
    update public.profiles set is_vendor = true where id = p_keeper;
  end if;

  delete from public.profiles where id = p_dupe;

  return 'merged dupe ' || p_dupe || ' into keeper ' || p_keeper;
end;
$$;

revoke all on function public.jalsa_merge_profiles(uuid, uuid) from public;
revoke all on function public.jalsa_merge_profiles(uuid, uuid) from anon, authenticated;

-- ============================================================
-- ACCOUNT RECOVERY (admin-verified)  — for legacy anonymous accounts
-- ------------------------------------------------------------
-- Problem: an account created under the old anonymous auth has no password.
-- If the user cleared their browser / lost the session, they cannot prove
-- ownership, and the account is unreachable FOREVER without admin help. The
-- data is NOT lost (it is keyed by profiles.id); only authentication is.
--
-- Solution: a help-request queue. The stranded user re-signs up with a NEW
-- account (phone + password), then asks for recovery. An admin verifies them
-- (WhatsApp to the phone) and runs jalsa_claim_account(new_id, old_id), which
-- moves the OLD account's data onto the NEW login. No browser needed.
--
-- Both functions are SECURITY DEFINER + admin-gated, and NOT granted to anon.
-- ============================================================

create table if not exists public.recovery_requests (
  id uuid primary key default gen_random_uuid(),
  -- The account asking. Nullable: a stranded user often cannot sign in at all,
  -- so anyone may file a request. The admin verifies by phone before acting.
  claimant_id uuid references auth.users(id) on delete set null,
  claimant_phone text,
  claimant_name text,
  target_phone text,                     -- the OLD account's phone (what they claim)
  note text,
  status text not null default 'open' check (status in ('open','resolved','rejected')),
  resolved_by uuid references auth.users(id) on delete set null,
  resolved_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists recovery_requests_status_idx on public.recovery_requests (status, created_at desc);
alter table public.recovery_requests enable row level security;

-- If this table predates the "anyone can file" change, relax the FK so a
-- signed-out stranded user can file (signed out => claimant_id null).
alter table public.recovery_requests alter column claimant_id drop not null;
alter table public.recovery_requests drop constraint if exists recovery_requests_claimant_id_fkey;
alter table public.recovery_requests
  add constraint recovery_requests_claimant_id_fkey
  foreign key (claimant_id) references auth.users(id) on delete set null;

-- Anyone (signed in or not) may FILE a recovery request: a stranded legacy user
-- usually cannot authenticate at all. Admin verifies identity by phone.
drop policy if exists "Anyone can file recovery request" on public.recovery_requests;
create policy "Anyone can file recovery request" on public.recovery_requests
  for insert to anon, authenticated with check (true);
-- Read own (if signed in) or all (admin).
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

-- Server-side filing: derive claimant_id from auth.uid() (never trust the
-- client), and only set it when that user actually exists in auth.users —
-- otherwise leave it null. This makes the endpoint work for signed-out users
-- and for stale sessions, and can't trip the auth.users FK.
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

  -- only link the request to a real auth user when one exists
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

-- PostgREST caches the schema; without this the new RPC 404s until a restart.
notify pgrst, 'reload schema';

-- Move all of old_id's data onto new_id and remove the old profile.
-- Refuses if the old account is another live login (has an email identity) or
-- owns a storefront unless p_move_vendor is true (explicit admin decision).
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
  -- Called from the Supabase SQL Editor (service role) there is no end-user
  -- JWT, so auth.uid() is null. Allow that; otherwise require an admin JWT.
  -- (Execute is already revoked from anon/authenticated, so they can't call it.)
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

  -- Old must be unusable from the app. The app ONLY logs in with
  -- p<last10digits>@jalsa.app, so an account is reachable iff its auth email is
  -- exactly that. Any other email (personal address, empty/anonymous) cannot be
  -- typed into the login form => it is stranded and safe to claim.
  select email into v_old_email from auth.users where id = p_old_id;
  if v_old_email is not null and v_old_email = 'p' || right(regexp_replace(
       coalesce((select phone from public.profiles where id = p_old_id), ''),
       '\D', '', 'g'), 10) || '@jalsa.app' then
    return 'old account already has an app login (p…@jalsa.app); it is not stranded — do not claim';
  end if;

  if exists (select 1 from public.vendors where owner_id = p_old_id) and not p_move_vendor then
    return 'old account owns a storefront; re-run with p_move_vendor = true to move it';
  end if;

  -- saved
  insert into public.saved_products (customer_id, product_id, created_at)
    select p_new_id, product_id, created_at from public.saved_products where customer_id = p_old_id
  on conflict (customer_id, product_id) do nothing;
  delete from public.saved_products where customer_id = p_old_id;

  -- cart
  v_new_cart := (select id from public.carts where customer_id = p_new_id);
  if v_new_cart is null then
    insert into public.carts (customer_id) values (p_new_id) returning id into v_new_cart;
  end if;
  insert into public.cart_items (cart_id, product_id, quantity, price_snapshot)
    select v_new_cart, ci.product_id, ci.quantity, ci.price_snapshot
    from public.cart_items ci join public.carts c on c.id = ci.cart_id
    where c.customer_id = p_old_id;
  delete from public.carts where customer_id = p_old_id;

  -- orders, consents, analytics
  update public.order_intents set customer_id = p_new_id where customer_id = p_old_id;
  update public.user_consents set user_id = p_new_id where user_id = p_old_id;
  update public.whatsapp_clicks
     set payload = jsonb_set(payload, '{customer_key}', to_jsonb(p_new_id::text))
   where payload->>'customer_key' = p_old_id::text;

  -- storefront, only when explicitly allowed
  if p_move_vendor then
    update public.vendors set owner_id = p_new_id where owner_id = p_old_id;
    update public.profiles set is_vendor = true where id = p_new_id and not is_vendor;
  end if;

  -- carry the display name if the new profile is blank
  update public.profiles n
     set full_name = coalesce(nullif(trim(n.full_name), ''), o.full_name)
    from public.profiles o
   where n.id = p_new_id and o.id = p_old_id;

  delete from public.profiles where id = p_old_id;   -- old profile gone; auth user can be deleted separately

  return 'claimed old ' || p_old_id || ' into new ' || p_new_id ||
         case when p_move_vendor then ' (storefront moved)' else '' end;
end;
$$;

revoke all on function public.jalsa_claim_account(uuid, uuid, boolean) from public;
revoke all on function public.jalsa_claim_account(uuid, uuid, boolean) from anon, authenticated;

-- ONE-CLICK CLAIM BY PHONE (admin).
-- Given a phone number, find the stranded legacy (anonymous) profile and the
-- newest real (email/password) profile for that number, then move the legacy
-- data onto the real one. No ids to copy. Use after verifying the person.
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

  -- An account is REACHABLE only if its auth email is exactly the app login
  -- p<last10digits>@jalsa.app. Anything else (personal email, empty/anonymous)
  -- cannot be typed into the app => stranded. Prefer the OLDEST stranded one.
  select p.id into v_old
  from public.profiles p
  join auth.users u on u.id = p.id
  where right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) = v_key
    and coalesce(u.email, '') is distinct from
        ('p' || right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) || '@jalsa.app')
  order by p.created_at asc
  limit 1;

  if v_old is null then
    -- Distinguish "no account at all" from "accounts exist but all can log in".
    if not exists (
      select 1 from public.profiles p
      where right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) = v_key
    ) then
      return 'no account at all for this phone — check the number matches what they used';
    end if;
    return 'every account for this phone can already log in — nothing to recover';
  end if;

  -- newest REACHABLE account for this phone = the app login to restore onto
  select p.id into v_new
  from public.profiles p
  join auth.users u on u.id = p.id
  where right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) = v_key
    and u.email = ('p' || right(regexp_replace(coalesce(p.phone,''),'\D','','g'),10) || '@jalsa.app')
  order by p.created_at desc
  limit 1;

  if v_new is null then
    -- No app login for this number yet: they must sign up fresh first.
    return 'no app login for this phone yet — sign up once in the app with this same number, then Restore again';
  end if;

  if v_new = v_old then
    return 'nothing to do: the only account for this phone already logs in';
  end if;

  return public.jalsa_claim_account(v_new, v_old, p_move_vendor);
end;
$$;

revoke all on function public.jalsa_claim_by_phone(text, boolean) from public;
revoke all on function public.jalsa_claim_by_phone(text, boolean) from anon;
-- Admin panel calls this as an authenticated user; the function itself enforces
-- is_admin(), so granting execute to `authenticated` is required and safe.
grant execute on function public.jalsa_claim_by_phone(text, boolean) to authenticated;

notify pgrst, 'reload schema';

-- Read-only helper: does a stranded account exist for this phone?
-- Safe for anon: returns only boolean, never exposes the profile or its data.
--
-- Three eras of accounts exist:
--   1) email-verification era  -> auth email is a personal address (gmail…)
--   2) anonymous era           -> auth email is null
--   3) phone+password era      -> auth email is exactly p<last10>@jalsa.app
-- Only era 3 can be typed into the app's login form; 1 and 2 are stranded.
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
      and coalesce(u.email, '') is distinct from
          ('p' || right(regexp_replace(coalesce(p.phone, ''), '\D', '', 'g'), 10) || '@jalsa.app')
  );
$$;
revoke all on function public.jalsa_phone_has_legacy_account(text) from public;
grant execute on function public.jalsa_phone_has_legacy_account(text) to anon, authenticated;
