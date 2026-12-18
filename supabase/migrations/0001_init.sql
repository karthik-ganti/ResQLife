-- ResQLife: initial schema for all modules.
-- Run once in the Supabase dashboard: SQL Editor -> New query -> paste this file -> Run.
-- Every table has row-level security (RLS): users see only their own rows; admins see everything.

create extension if not exists postgis;
create extension if not exists pg_trgm;

-- =====================================================================
-- Helpers
-- =====================================================================

create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- Tables store a plain lat/lng (easy for the app) plus a PostGIS point (fast distance search).
-- This trigger keeps the point in step with lat/lng.
create or replace function public.sync_location()
returns trigger language plpgsql as $$
begin
  if new.lat is null or new.lng is null then
    new.location = null;
  else
    if new.lat not between -90 and 90 or new.lng not between -180 and 180 then
      raise exception 'Invalid coordinates';
    end if;
    new.location = st_setsrid(st_makepoint(new.lng, new.lat), 4326)::geography;
  end if;
  return new;
end $$;

-- =====================================================================
-- Profiles (one row per signed-up user)
-- =====================================================================

create table public.profiles (
  id                 uuid primary key references auth.users(id) on delete cascade,
  full_name          text not null default '',
  phone              text,
  role               text not null default 'user' check (role in ('user', 'driver', 'admin')),
  date_of_birth      date,
  sex                text check (sex in ('male', 'female', 'other')),
  blood_group        text check (blood_group in ('A+','A-','B+','B-','AB+','AB-','O+','O-')),
  height_cm          numeric(5,1) check (height_cm between 50 and 250),
  weight_kg          numeric(5,1) check (weight_kg between 2 and 300),
  activity_level     text check (activity_level in ('sedentary','light','moderate','active','very_active')),
  diet_type          text check (diet_type in ('veg','non_veg','eggetarian','vegan')),
  conditions         text[] not null default '{}',
  allergies          text[] not null default '{}',
  preferred_language text not null default 'en' check (preferred_language in ('en','te','hi')),
  caretaker_id       uuid references public.profiles(id) on delete set null,
  fcm_token          text,
  ai_consent         boolean not null default false,
  onboarded          boolean not null default false,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);

create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

-- Defined after profiles because it reads that table.
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

-- Users may not make themselves admin. Admins are promoted from the SQL editor
-- (which runs without a user, so the check below is skipped there):
--   update public.profiles set role = 'admin' where id = '<user uuid>';
create or replace function public.guard_profile_role()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or new.role <> 'admin' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.role = 'admin' then
    return new;
  end if;
  if not public.is_admin() then
    raise exception 'Only an admin can grant the admin role';
  end if;
  return new;
end $$;

create trigger profiles_guard_role before insert or update on public.profiles
  for each row execute function public.guard_profile_role();

-- Create the profile row automatically when someone signs up.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name, phone)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', ''), new.phone);
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create table public.emergency_contacts (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles(id) on delete cascade,
  name       text not null,
  phone      text not null,
  relation   text,
  created_at timestamptz not null default now()
);
create index on public.emergency_contacts (user_id);

-- =====================================================================
-- Module 2: Blood donation
-- =====================================================================

create table public.donors (
  user_id             uuid primary key references public.profiles(id) on delete cascade,
  available           boolean not null default true,
  last_donation_date  date,
  lat                 double precision,
  lng                 double precision,
  location            geography(point, 4326), -- kept in sync with lat/lng by trigger
  location_updated_at timestamptz,
  created_at          timestamptz not null default now()
);
create index on public.donors using gist (location);
create trigger donors_sync_location before insert or update of lat, lng on public.donors
  for each row execute function public.sync_location();

create table public.blood_requests (
  id            uuid primary key default gen_random_uuid(),
  requester_id  uuid not null references public.profiles(id) on delete cascade,
  patient_name  text not null,
  blood_group   text not null check (blood_group in ('A+','A-','B+','B-','AB+','AB-','O+','O-')),
  units         int not null default 1 check (units between 1 and 10),
  hospital_name text,
  lat           double precision not null,
  lng           double precision not null,
  location      geography(point, 4326), -- kept in sync with lat/lng by trigger
  urgency       text not null default 'normal' check (urgency in ('normal','urgent','critical')),
  status        text not null default 'open' check (status in ('open','fulfilled','cancelled')),
  needed_by     timestamptz,
  created_at    timestamptz not null default now()
);
create index on public.blood_requests using gist (location);
create trigger blood_requests_sync_location before insert or update of lat, lng on public.blood_requests
  for each row execute function public.sync_location();

create table public.donor_responses (
  id           uuid primary key default gen_random_uuid(),
  request_id   uuid not null references public.blood_requests(id) on delete cascade,
  donor_id     uuid not null references public.profiles(id) on delete cascade,
  status       text not null default 'notified' check (status in ('notified','accepted','declined')),
  responded_at timestamptz,
  created_at   timestamptz not null default now(),
  unique (request_id, donor_id)
);

-- Which donor blood groups can give to a recipient group (red cell compatibility).
create or replace function public.compatible_donor_groups(recipient text)
returns text[] language sql immutable as $$
  select case recipient
    when 'O-'  then array['O-']
    when 'O+'  then array['O+','O-']
    when 'A-'  then array['A-','O-']
    when 'A+'  then array['A+','A-','O+','O-']
    when 'B-'  then array['B-','O-']
    when 'B+'  then array['B+','B-','O+','O-']
    when 'AB-' then array['AB-','A-','B-','O-']
    when 'AB+' then array['AB+','AB-','A+','A-','B+','B-','O+','O-']
  end;
$$;

-- Eligible, compatible, available donors nearest to a blood request.
-- Eligibility: age 18-65, weight >= 45 kg, >= 90 days since last donation (men), >= 120 days (others).
-- Returns no names or phone numbers: contact details are shared only after a donor accepts.
create or replace function public.match_donors(p_request_id uuid, p_radius_km numeric default 25, p_limit int default 20)
returns table (donor_id uuid, blood_group text, distance_km numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  req public.blood_requests;
begin
  select * into req from public.blood_requests where id = p_request_id;
  if not found then
    raise exception 'Blood request not found';
  end if;
  if req.requester_id <> auth.uid() and not public.is_admin() then
    raise exception 'Not allowed';
  end if;

  return query
  select d.user_id,
         p.blood_group,
         round((st_distance(d.location, req.location) / 1000)::numeric, 2)
  from public.donors d
  join public.profiles p on p.id = d.user_id
  where d.available
    and d.location is not null
    and d.user_id <> req.requester_id
    and p.blood_group = any (public.compatible_donor_groups(req.blood_group))
    and p.date_of_birth is not null
    and p.date_of_birth between current_date - interval '65 years' and current_date - interval '18 years'
    and coalesce(p.weight_kg, 0) >= 45
    and (d.last_donation_date is null
         or d.last_donation_date <= current_date - (case when p.sex = 'male' then 90 else 120 end))
    and st_dwithin(d.location, req.location, p_radius_km * 1000)
  order by st_distance(d.location, req.location)
  limit p_limit;
end $$;

-- =====================================================================
-- Module 1: Ambulance
-- =====================================================================

create table public.ambulances (
  id                  uuid primary key default gen_random_uuid(),
  driver_id           uuid not null unique references public.profiles(id) on delete cascade,
  vehicle_number      text not null,
  ambulance_type      text not null default 'basic' check (ambulance_type in ('basic','advanced')),
  status              text not null default 'offline' check (status in ('offline','available','busy')),
  lat                 double precision,
  lng                 double precision,
  location            geography(point, 4326), -- kept in sync with lat/lng by trigger
  location_updated_at timestamptz,
  verified            boolean not null default false,
  created_at          timestamptz not null default now()
);
create index on public.ambulances using gist (location);
create trigger ambulances_sync_location before insert or update of lat, lng on public.ambulances
  for each row execute function public.sync_location();

create table public.ambulance_requests (
  id             uuid primary key default gen_random_uuid(),
  requester_id   uuid not null references public.profiles(id) on delete cascade,
  ambulance_id   uuid references public.ambulances(id) on delete set null,
  lat            double precision not null, -- pickup point
  lng            double precision not null,
  location       geography(point, 4326), -- kept in sync with lat/lng by trigger
  pickup_address text,
  notes          text,
  status         text not null default 'requested'
                 check (status in ('requested','accepted','en_route','arrived','completed','cancelled')),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
create index on public.ambulance_requests using gist (location);
create trigger ambulance_requests_sync_location before insert or update of lat, lng on public.ambulance_requests
  for each row execute function public.sync_location();
create trigger ambulance_requests_updated_at before update on public.ambulance_requests
  for each row execute function public.set_updated_at();

create table public.ambulance_request_events (
  id         bigint generated always as identity primary key,
  request_id uuid not null references public.ambulance_requests(id) on delete cascade,
  status     text not null,
  created_at timestamptz not null default now()
);

create or replace function public.log_ambulance_status()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.status is distinct from old.status then
    insert into public.ambulance_request_events (request_id, status) values (new.id, new.status);
  end if;
  return new;
end $$;

create trigger ambulance_requests_log after insert or update on public.ambulance_requests
  for each row execute function public.log_ambulance_status();

-- Verified, available ambulances nearest to a point.
create or replace function public.nearest_ambulances(p_lat double precision, p_lng double precision,
                                                     p_radius_km numeric default 30, p_limit int default 10)
returns table (ambulance_id uuid, vehicle_number text, ambulance_type text, distance_km numeric,
               lat double precision, lng double precision)
language sql stable security definer set search_path = public as $$
  select a.id, a.vehicle_number, a.ambulance_type,
         round((st_distance(a.location, st_makepoint(p_lng, p_lat)::geography) / 1000)::numeric, 2),
         st_y(a.location::geometry), st_x(a.location::geometry)
  from public.ambulances a
  where a.verified and a.status = 'available' and a.location is not null
    and st_dwithin(a.location, st_makepoint(p_lng, p_lat)::geography, p_radius_km * 1000)
  order by st_distance(a.location, st_makepoint(p_lng, p_lat)::geography)
  limit p_limit;
$$;

-- Contact details are shared only once someone has agreed to help.
create or replace function public.accepted_donor_contacts(p_request_id uuid)
returns table (donor_id uuid, full_name text, phone text, blood_group text)
language sql stable security definer set search_path = public as $$
  select p.id, p.full_name, p.phone, p.blood_group
  from public.donor_responses r
  join public.blood_requests b on b.id = r.request_id
  join public.profiles p on p.id = r.donor_id
  where r.request_id = p_request_id and r.status = 'accepted'
    and (b.requester_id = auth.uid() or public.is_admin());
$$;

create or replace function public.assigned_driver_contact(p_request_id uuid)
returns table (full_name text, phone text, vehicle_number text)
language sql stable security definer set search_path = public as $$
  select p.full_name, p.phone, a.vehicle_number
  from public.ambulance_requests r
  join public.ambulances a on a.id = r.ambulance_id
  join public.profiles p on p.id = a.driver_id
  where r.id = p_request_id and (r.requester_id = auth.uid() or public.is_admin());
$$;

-- The driver who accepted a request sees the patient's name and phone.
create or replace function public.assigned_requester_contact(p_request_id uuid)
returns table (full_name text, phone text)
language sql stable security definer set search_path = public as $$
  select p.full_name, p.phone
  from public.ambulance_requests r
  join public.ambulances a on a.id = r.ambulance_id
  join public.profiles p on p.id = r.requester_id
  where r.id = p_request_id and (a.driver_id = auth.uid() or public.is_admin());
$$;

-- =====================================================================
-- Module 3: SOS
-- =====================================================================

create table public.sos_events (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  lat         double precision,
  lng         double precision,
  location    geography(point, 4326), -- kept in sync with lat/lng by trigger
  message     text,
  status      text not null default 'active' check (status in ('active','resolved')),
  created_at  timestamptz not null default now(),
  resolved_at timestamptz
);
create trigger sos_events_sync_location before insert or update of lat, lng on public.sos_events
  for each row execute function public.sync_location();

-- =====================================================================
-- Modules 4, 5, 6: Medicines, reminders, appointments, in-app AI calls
-- =====================================================================

create table public.medicines (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references public.profiles(id) on delete cascade,
  name             text not null,
  composition      text,
  dosage           text,
  form             text not null default 'tablet'
                   check (form in ('tablet','capsule','syrup','injection','drops','inhaler','other')),
  instructions     text,
  times            time[] not null default '{}',
  days_of_week     int[] not null default '{1,2,3,4,5,6,7}',
  start_date       date not null default current_date,
  end_date         date,
  stock_count      int,
  refill_threshold int,
  expiry_date      date,
  prescribed_by    text,
  source           text not null default 'manual' check (source in ('manual','prescription','image')),
  active           boolean not null default true,
  created_at       timestamptz not null default now()
);
create index on public.medicines (user_id);

create table public.dose_logs (
  id           uuid primary key default gen_random_uuid(),
  medicine_id  uuid not null references public.medicines(id) on delete cascade,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  scheduled_at timestamptz not null,
  status       text not null check (status in ('taken','skipped','snoozed','missed')),
  logged_at    timestamptz not null default now(),
  unique (medicine_id, scheduled_at)
);
create index on public.dose_logs (user_id, scheduled_at);

create table public.appointments (
  id                   uuid primary key default gen_random_uuid(),
  user_id              uuid not null references public.profiles(id) on delete cascade,
  kind                 text not null default 'appointment' check (kind in ('appointment','checkup')),
  title                text not null,
  doctor_name          text,
  hospital             text,
  scheduled_at         timestamptz not null,
  repeat_rule          text not null default 'none' check (repeat_rule in ('none','monthly','custom')),
  repeat_interval_days int,
  notes                text,
  call_reminder        boolean not null default true,
  status               text not null default 'scheduled'
                       check (status in ('scheduled','confirmed','callback_requested','completed','cancelled')),
  created_at           timestamptz not null default now()
);
create index on public.appointments (scheduled_at) where status = 'scheduled';

create table public.call_logs (
  id             uuid primary key default gen_random_uuid(),
  appointment_id uuid not null references public.appointments(id) on delete cascade,
  user_id        uuid not null references public.profiles(id) on delete cascade,
  called_user_id uuid not null references public.profiles(id) on delete cascade, -- patient or caretaker
  attempt        int not null default 1,
  script         text,
  rang_at        timestamptz not null default now(),
  outcome        text check (outcome in ('answered','missed','declined')),
  response       text check (response in ('confirm','callback','none')),
  speech_text    text,
  created_at     timestamptz not null default now()
);

-- =====================================================================
-- Module 8: Health records vault
-- =====================================================================

create table public.reports (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  title       text not null,
  report_type text not null default 'lab'
              check (report_type in ('lab','prescription','scan','discharge','other')),
  report_date date,
  file_path   text not null, -- path inside the private "reports" storage bucket
  mime_type   text,
  ai_summary  text,
  ai_status   text not null default 'pending' check (ai_status in ('pending','done','failed','skipped')),
  created_at  timestamptz not null default now()
);
create index on public.reports (user_id);

create table public.report_values (
  id          uuid primary key default gen_random_uuid(),
  report_id   uuid not null references public.reports(id) on delete cascade,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  test_name   text not null,
  value       numeric,
  value_text  text,
  unit        text,
  ref_low     numeric,
  ref_high    numeric,
  flag        text check (flag in ('low','normal','high')),
  measured_on date
);
create index on public.report_values (user_id, test_name);

-- =====================================================================
-- Module 9: Nutrition
-- =====================================================================

create table public.meal_plans (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  targets     jsonb not null,
  plan        jsonb not null,
  source      text not null check (source in ('ai','rules')),
  valid_until date not null,
  created_at  timestamptz not null default now()
);

-- =====================================================================
-- Module 10: Medicine catalogue (imported from the Kaggle Indian medicine dataset)
-- =====================================================================

create table public.medicine_catalog (
  id           bigint generated always as identity primary key,
  name         text not null,
  composition  text,
  manufacturer text,
  pack_size    text,
  type         text,
  uses         text,
  side_effects text
);
create index medicine_catalog_name_trgm on public.medicine_catalog using gin (name gin_trgm_ops);

create index medicine_catalog_composition_trgm on public.medicine_catalog using gin (composition gin_trgm_ops);

-- Fuzzy search by name, for a name the user types.
create or replace function public.search_medicines(q text, p_limit int default 5)
returns table (id bigint, name text, composition text, manufacturer text, pack_size text, type text,
               uses text, side_effects text, score real, matched text)
language sql stable as $$
  select m.id, m.name, m.composition, m.manufacturer, m.pack_size, m.type, m.uses, m.side_effects,
         similarity(m.name, q), q
  from public.medicine_catalog m
  where m.name % q
  order by similarity(m.name, q) desc
  limit least(p_limit, 20);
$$;

-- Best catalogue matches for several text lines read from a strip or box (OCR or AI).
-- Each candidate is matched by name; a product keeps its best-scoring line.
create or replace function public.match_medicines(candidates text[], p_limit int default 5)
returns table (id bigint, name text, composition text, manufacturer text, pack_size text, type text,
               uses text, side_effects text, score real, matched text)
language sql stable as $$
  select b.id, b.name, b.composition, b.manufacturer, b.pack_size, b.type, b.uses, b.side_effects,
         b.score, b.matched
  from (
    select distinct on (m.id) m.*, similarity(m.name, c) as score, c as matched
    from unnest(candidates[1:10]) as c
    join public.medicine_catalog m on m.name % c
    order by m.id, similarity(m.name, c) desc
  ) b
  order by b.score desc
  limit least(p_limit, 20);
$$;

-- =====================================================================
-- Module 7: Admin audit log
-- =====================================================================

create table public.audit_log (
  id         bigint generated always as identity primary key,
  actor_id   uuid references public.profiles(id) on delete set null,
  action     text not null,
  entity     text,
  entity_id  text,
  details    jsonb,
  created_at timestamptz not null default now()
);

-- =====================================================================
-- Row-level security
-- =====================================================================

alter table public.profiles                 enable row level security;
alter table public.emergency_contacts       enable row level security;
alter table public.donors                   enable row level security;
alter table public.blood_requests           enable row level security;
alter table public.donor_responses          enable row level security;
alter table public.ambulances               enable row level security;
alter table public.ambulance_requests       enable row level security;
alter table public.ambulance_request_events enable row level security;
alter table public.sos_events               enable row level security;
alter table public.medicines                enable row level security;
alter table public.dose_logs                enable row level security;
alter table public.appointments             enable row level security;
alter table public.call_logs                enable row level security;
alter table public.reports                  enable row level security;
alter table public.report_values            enable row level security;
alter table public.meal_plans               enable row level security;
alter table public.medicine_catalog         enable row level security;
alter table public.audit_log                enable row level security;

-- Profiles: own row, plus the caretaker can read the patient they look after.
create policy profiles_select on public.profiles for select
  using (id = auth.uid() or caretaker_id = auth.uid() or public.is_admin());
create policy profiles_update on public.profiles for update
  using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());

-- Tables owned through a user_id column: owner has full access, admin too.
do $$
declare t text;
begin
  foreach t in array array['emergency_contacts','donors','sos_events','medicines','dose_logs',
                           'appointments','reports','report_values','meal_plans']
  loop
    execute format(
      'create policy %1$s_owner on public.%1$s for all
         using (user_id = auth.uid() or public.is_admin())
         with check (user_id = auth.uid() or public.is_admin())', t);
  end loop;
end $$;

-- Helpers for policies that would otherwise reference each other (Postgres rejects
-- policy recursion). security definer = they read the tables without RLS.
create or replace function public.owns_blood_request(p_request_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.blood_requests where id = p_request_id and requester_id = auth.uid());
$$;
create or replace function public.notified_for_blood_request(p_request_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.donor_responses where request_id = p_request_id and donor_id = auth.uid());
$$;
create or replace function public.my_verified_ambulance_id()
returns uuid language sql stable security definer set search_path = public as $$
  select id from public.ambulances where driver_id = auth.uid() and verified;
$$;

-- Blood requests: requester manages; a donor who was notified can read the request.
create policy blood_requests_owner on public.blood_requests for all
  using (requester_id = auth.uid() or public.is_admin())
  with check (requester_id = auth.uid() or public.is_admin());
create policy blood_requests_notified_donor on public.blood_requests for select
  using (public.notified_for_blood_request(blood_requests.id));

-- Donor responses: the requester creates them (notifies matched donors) and reads them;
-- the donor reads and answers their own.
create policy donor_responses_donor_read on public.donor_responses for select
  using (donor_id = auth.uid() or public.is_admin());
create policy donor_responses_donor_answer on public.donor_responses for update
  using (donor_id = auth.uid()) with check (donor_id = auth.uid());
create policy donor_responses_requester_read on public.donor_responses for select
  using (public.owns_blood_request(donor_responses.request_id));
create policy donor_responses_requester_insert on public.donor_responses for insert
  with check (public.owns_blood_request(donor_responses.request_id));

-- Ambulances: driver manages own vehicle (cannot self-verify); anyone signed in can see verified ones.
create policy ambulances_driver on public.ambulances for all
  using (driver_id = auth.uid() or public.is_admin())
  with check (driver_id = auth.uid() or public.is_admin());
create policy ambulances_public on public.ambulances for select
  using (verified and auth.uid() is not null);

-- Stop drivers from verifying their own vehicle.
create or replace function public.guard_ambulance_verified()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or auth.uid() is null then
    return new;
  end if;
  if tg_op = 'INSERT' and new.verified then
    raise exception 'Only an admin can verify an ambulance';
  end if;
  if tg_op = 'UPDATE' and new.verified is distinct from old.verified then
    raise exception 'Only an admin can verify an ambulance';
  end if;
  return new;
end $$;
create trigger ambulances_guard_verified before insert or update on public.ambulances
  for each row execute function public.guard_ambulance_verified();

-- Ambulance requests: the requester manages theirs. A verified driver sees open requests and
-- the ones assigned to them, may take an open one, and may move their own through the statuses.
create policy ambulance_requests_requester on public.ambulance_requests for all
  using (requester_id = auth.uid() or public.is_admin())
  with check (requester_id = auth.uid() or public.is_admin());
create policy ambulance_requests_driver_read on public.ambulance_requests for select
  using (public.my_verified_ambulance_id() is not null
         and (ambulance_id = public.my_verified_ambulance_id()
              or (status = 'requested' and ambulance_id is null)));
create policy ambulance_requests_driver_update on public.ambulance_requests for update
  using (public.my_verified_ambulance_id() is not null
         and (ambulance_id = public.my_verified_ambulance_id()
              or (status = 'requested' and ambulance_id is null)))
  with check (ambulance_id = public.my_verified_ambulance_id());

create policy ambulance_request_events_read on public.ambulance_request_events for select
  using (exists (select 1 from public.ambulance_requests r where r.id = request_id
                 and (r.requester_id = auth.uid() or public.is_admin()
                      or exists (select 1 from public.ambulances a where a.id = r.ambulance_id and a.driver_id = auth.uid()))));

-- Call logs: written by the phone (own calls) and the backend (caretaker calls); the patient and caretaker can read and answer.
create policy call_logs_read on public.call_logs for select
  using (user_id = auth.uid() or called_user_id = auth.uid() or public.is_admin());
create policy call_logs_answer on public.call_logs for update
  using (called_user_id = auth.uid()) with check (called_user_id = auth.uid());
-- The phone logs its own on-device reminder calls, only for the user's own appointments.
create policy call_logs_insert_own on public.call_logs for insert
  with check (user_id = auth.uid() and called_user_id = auth.uid()
              and exists (select 1 from public.appointments a where a.id = appointment_id and a.user_id = auth.uid()));

-- Medicine catalogue: read-only for signed-in users.
create policy medicine_catalog_read on public.medicine_catalog for select
  using (auth.uid() is not null);

-- Audit log: admins only.
create policy audit_log_admin on public.audit_log for select using (public.is_admin());

-- =====================================================================
-- Storage: private bucket for reports, one folder per user (<user id>/<file>)
-- =====================================================================

insert into storage.buckets (id, name, public) values ('reports', 'reports', false)
on conflict (id) do nothing;

create policy reports_files_owner_read on storage.objects for select
  using (bucket_id = 'reports' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));
create policy reports_files_owner_insert on storage.objects for insert
  with check (bucket_id = 'reports' and (storage.foldername(name))[1] = auth.uid()::text);
create policy reports_files_owner_delete on storage.objects for delete
  using (bucket_id = 'reports' and (storage.foldername(name))[1] = auth.uid()::text);

-- =====================================================================
-- Realtime: live ambulance location and request status
-- =====================================================================

alter publication supabase_realtime add table public.ambulances, public.ambulance_requests, public.call_logs;
