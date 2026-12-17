-- Aidacare Category Management: database setup (Supabase, Postgres).
-- Plain tables with clear column names, so the data can move later to SharePoint or SQL Server.
-- Every table exports to CSV as it is (Supabase Table Editor > Export, or any SQL client).
--
-- Who can read what (Row Level Security), David Owen's step 2 (Paula, 27 Nov 2026):
--   Always public, no login: managers, manager_categories_to_add, category_groups, categories, category_needs,
--     category_main_competitors, category_gbb_competitors, category_range_extras, products, product_specs,
--     product_placements, product_codes, product_sizes, retailers, retailer_store_states, settings, sections.
--   Behind a "Visible to sales" switch (sections table; the team can always read them, anyone can when switched on):
--     why_buy: product_selling_points, why_people_buy, why_people_buy_comparison, open_checks, why_people_buy_progress (on)
--     competitor_prices: product_competitors, competitor_prices, competitor_price_history (on)      flyers: product_flyers (on)
--     online_prices: online_prices (off)      decisions: product_internal (off)      price_changes: price_changes (off)
--     review: competitor_reviews, product_review_status, suggestions, product_reviews, product_review_competitors,
--       category_reviews (off). The step 3 tables are written only through their functions.
--   Always team only, no switch: product_costs, product_sales, retailer_sales_info, retailer_codes,
--     retailer_net_prices, change_history, members, data_uploads, sales_by_sku, gp_item_prices, gp_price_levels,
--     average_sell_prices.
--   Only Paula (role admin) changes the board and switches sections. Every change is copied to change_history.
-- Prices are compared GST-free, as they are. No GST is added anywhere.

-- ---------- team list ----------
create table if not exists public.members (
  email      text primary key,
  name       text,
  role       text not null default 'team' check (role in ('team','admin')),
  added_at   timestamptz not null default now()
);

create or replace function public.is_team()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.members m
    where lower(m.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;
revoke all on function public.is_team() from public;
grant execute on function public.is_team() to anon, authenticated;

-- ---------- public tables ----------
create table public.managers (
  manager_id   text primary key,
  name         text not null,
  sort_order   integer not null
);

-- Categories a manager owns that are not on the board yet (shown as "Not on the board yet").
create table public.manager_categories_to_add (
  manager_id     text not null references public.managers on delete cascade,
  sort_order     integer not null,
  category_name  text not null,
  primary key (manager_id, sort_order)
);

-- Main categories that open a page of their sub categories (for example Scooters).
create table public.category_groups (
  group_id    text primary key,
  name        text not null,
  sort_order  integer not null
);

create table public.categories (
  category_id              text primary key,
  name                     text not null,
  short_name               text,
  sort_order               numeric not null,
  manager_id               text not null references public.managers,
  group_id                 text references public.category_groups,
  owner_name               text,          -- set when the category moved to another manager
  owner_since              date,
  note                     text,
  prices_pending           boolean not null default false,
  competitors_checked_on   date,          -- checked, and no competitor prices online
  main_competitors_source  text,
  main_competitors_note    text,
  gbb_note                 text
);

-- Good / Better / Best rows (customer needs) for a category.
create table public.category_needs (
  category_id  text not null references public.categories on delete cascade,
  sort_order   integer not null,
  need         text not null,
  primary key (category_id, sort_order)
);

create table public.category_main_competitors (
  category_id  text not null references public.categories on delete cascade,
  sort_order   integer not null,
  brand        text not null,
  primary key (category_id, sort_order)
);

-- Competitor products named for a Good / Better / Best slot.
create table public.category_gbb_competitors (
  category_id      text not null references public.categories on delete cascade,
  sort_order       integer not null,
  need             text not null,
  tier             text not null,
  competitor_name  text not null,
  note             text,
  primary key (category_id, sort_order)
);

-- Products in our range that are not on the board, shown in the GBB grid.
create table public.category_range_extras (
  category_id   text not null references public.categories on delete cascade,
  sort_order    integer not null,
  need          text not null,
  tier          text not null,
  product_name  text not null,
  note          text,
  primary key (category_id, sort_order)
);

create table public.products (
  product_id        text primary key,
  category_id       text not null references public.categories,
  name              text not null,
  sort_order        numeric not null default 0,
  image_path        text,
  is_aspire         boolean not null default false,
  discontinued      boolean not null default false,
  status            text,                 -- for discontinued products, e.g. "On clearance while stock lasts"
  replacement       text,                 -- what to sell instead
  kind              text,
  flag              text,                 -- e.g. "Launch date TBC"
  comparison_flag   text,                 -- why the competitor comparison needs checking
  list_price        numeric,              -- our LIST, GST-free as it is
  size_type         text check (size_type in ('size','type')),
  reference_size    text,                 -- the size our LIST is compared at
  sizes_note        text,
  updated_at        timestamptz
);
create index products_category_idx on public.products (category_id);

create table public.product_specs (
  product_id  text not null references public.products on delete cascade,
  line_no     integer not null,
  spec        text not null,
  primary key (product_id, line_no)
);

create table public.product_placements (
  product_id  text not null references public.products on delete cascade,
  sort_order  integer not null,
  need        text not null,
  tier        text not null check (tier in ('Good','Better','Best')),
  primary key (product_id, sort_order)
);

create table public.product_codes (
  product_id  text not null references public.products on delete cascade,
  sort_order  integer not null,
  item_code   text not null,
  primary key (product_id, sort_order)
);

-- LIST by size (beds, mattresses) or by type (attendant or self propelled wheelchairs).
create table public.product_sizes (
  product_id         text not null references public.products on delete cascade,
  sort_order         integer not null,
  size_code          text not null,        -- LS, KS, LD, Q, AP, SP, ...
  item_codes         text,
  list_price         numeric,
  uses_product_list  boolean not null default false,  -- true: this size uses products.list_price
  primary key (product_id, sort_order)
);

create table public.product_selling_points (
  product_id  text not null references public.products on delete cascade,
  sort_order  integer not null,
  point       text not null,
  primary key (product_id, sort_order)
);

create table public.product_flyers (
  product_id  text not null references public.products on delete cascade,
  sort_order  integer not null,
  url         text not null,
  primary key (product_id, sort_order)
);

-- Competitor products per product: the board shows 3 slots, or 5 for Best tier products (competitor_no 1 to 5).
create table public.product_competitors (
  product_id       text not null references public.products on delete cascade,
  competitor_no    integer not null,
  competitor_name  text not null default '',
  primary key (product_id, competitor_no)
);

-- Up to 3 websites per competitor product (site_no 1 to 3).
create table public.competitor_prices (
  product_id     text not null,
  competitor_no  integer not null,
  site_no        integer not null,
  website        text not null default '',
  price          numeric,
  url            text,
  checked_on     date,
  note           text,
  both_types     boolean not null default false,  -- one price for the attendant and self propelled model
  primary key (product_id, competitor_no, site_no),
  foreign key (product_id, competitor_no) references public.product_competitors on delete cascade
);

-- Retailers and where they sell, for the customer's state filter.
create table public.retailers (
  website                   text primary key,
  sort_order                integer,
  delivers_australia_wide   boolean,       -- empty = not confirmed
  head_office_state         text,
  excluded_reason           text           -- marketplaces and similar: prices not counted
);

create table public.retailer_store_states (
  website     text not null references public.retailers on delete cascade,
  state       text not null check (state in ('NSW','VIC','QLD','SA','WA','TAS','ACT','NT')),
  sort_order  integer,
  primary key (website, state)
);

create table public.settings (
  settings_id                  integer primary key check (settings_id = 1),
  in_line_band_pct             numeric not null default 5,
  investigate_units_down_pct   numeric not null default 10,
  investigate_gap_pct          numeric not null default 30,
  updated_at                   timestamptz
);

-- ---------- team-only tables ----------
create table public.product_costs (
  product_id   text primary key references public.products on delete cascade,
  unit_cost    numeric,
  cost_source  text
);

create table public.product_sales (
  product_id           text primary key references public.products on delete cascade,
  units                integer,
  units_last_year      integer,
  net_price_per_unit   numeric,
  gm_pct               numeric,
  period               text,
  net_price_period     text,
  source               text,
  units_note           text,
  average_sell_price   numeric,   -- end customers only
  average_sell_units   integer
);

create table public.product_internal (
  product_id       text primary key references public.products on delete cascade,
  list_note        text,
  list_source      text,
  proposed_list    numeric,
  notes            text,
  decision         text,
  decision_reason  text,
  decision_date    date
);

-- Our products on other websites.
create table public.online_prices (
  product_id  text not null references public.products on delete cascade,
  site_no     integer not null,
  website     text not null default '',
  price       numeric,
  url         text,
  checked_on  date,
  note        text,
  primary key (product_id, site_no)
);

-- Competitor review with David, per product.
create table public.product_reviews (
  product_id         text primary key references public.products on delete cascade,
  extra_competitors  text,
  other_notes        text,
  review_date        date,
  applied_on         date,           -- when the agreed changes were applied
  updated_at         timestamptz
);

create table public.product_review_competitors (
  product_id       text not null references public.product_reviews on delete cascade,
  sort_order       integer not null,
  competitor_name  text not null,
  verdict          text,
  note             text,
  primary key (product_id, sort_order)
);

create table public.category_reviews (
  category_id      text primary key references public.categories on delete cascade,
  gaps             text,
  other_products   text,
  focus_6_months   text,
  focus_12_months  text,
  review_date      date,
  updated_at       timestamptz
);

-- What we sell to retailers (from the sales report).
create table public.retailer_sales_info (
  info_id     integer primary key check (info_id = 1),
  source      text,
  note        text,
  period      text,
  updated_at  timestamptz
);

create table public.retailer_codes (
  website        text not null,
  sort_order     integer not null,
  customer_code  text not null,
  primary key (website, sort_order)
);

create table public.retailer_net_prices (
  website        text not null,
  product_id     text not null references public.products on delete cascade,
  net_price      numeric,
  units          integer,
  lowest_price   numeric,
  highest_price  numeric,
  primary key (website, product_id)
);

-- Competitor and online price changes found by the weekly price check.
create table public.price_changes (
  change_id     bigint generated always as identity primary key,
  change_date   date not null,
  product_id    text,
  product_name  text,
  who           text,        -- "Aspire" or the competitor product
  website       text,
  old_price     numeric,
  new_price     numeric
);

create table public.change_history (
  history_id   bigint generated always as identity primary key,
  table_name   text not null,
  record_key   text,
  action       text not null,
  old_values   text,
  new_values   text,
  changed_at   timestamptz not null default now(),
  changed_by   text
);
create index change_history_table_idx on public.change_history (table_name, changed_at desc);

-- ---------- access ----------
do $$
declare t text;
  pub text[] := array['managers','manager_categories_to_add','category_groups','categories','category_needs',
    'category_main_competitors','category_gbb_competitors','category_range_extras','products','product_specs',
    'product_placements','product_codes','product_sizes','product_selling_points','product_flyers',
    'product_competitors','competitor_prices','retailers','retailer_store_states','settings'];
  team text[] := array['product_costs','product_sales','product_internal','online_prices','product_reviews',
    'product_review_competitors','category_reviews','retailer_sales_info','retailer_codes','retailer_net_prices',
    'price_changes'];
begin
  foreach t in array pub || team || array['change_history','members'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
  foreach t in array pub loop
    execute format('create policy %I on public.%I for select to anon, authenticated using (true)', t||'_read', t);
    execute format('grant select on public.%I to anon', t);
  end loop;
  foreach t in array team loop
    -- Team only. Tables with a "Visible to sales" switch get their read rule in the step 2 section below.
    execute format('create policy %I on public.%I for select to authenticated using (public.is_team())', t||'_read', t);
  end loop;
  foreach t in array pub || team loop
    execute format('create policy %I on public.%I for insert to authenticated with check (public.is_team())', t||'_insert', t);
    execute format('create policy %I on public.%I for update to authenticated using (public.is_team()) with check (public.is_team())', t||'_update', t);
    execute format('create policy %I on public.%I for delete to authenticated using (public.is_team())', t||'_delete', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

drop policy if exists members_read_team on public.members;
create policy members_read_team on public.members for select to authenticated using (public.is_team());
grant select on public.members to authenticated;
create policy change_history_read on public.change_history for select to authenticated using (public.is_team());
grant select on public.change_history to authenticated;

-- New tables get no automatic access: grant it table by table, as above.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated, public;

-- ---------- change history ----------
create or replace function public.log_change()
returns trigger language plpgsql security definer set search_path = public as $$
declare o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
        n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
        r jsonb := coalesce(n, o);
begin
  insert into public.change_history(table_name, record_key, action, old_values, new_values, changed_by)
  values (tg_table_name,
          concat_ws(' / ', r->>'product_id', r->>'category_id', r->>'website', r->>'manager_id', r->>'group_id',
                    r->>'settings_id', r->>'info_id', r->>'change_id', r->>'competitor_no', r->>'site_no', r->>'sort_order', r->>'line_no', r->>'state',
                    'reason ' || (r->>'reason_no'), 'reason_id ' || (r->>'reason_id'), 'comparison_id ' || (r->>'comparison_id'), 'check_id ' || (r->>'check_id'),
                    'section ' || (r->>'section_id')),
          lower(tg_op), o::text, n::text, coalesce(auth.jwt() ->> 'email', 'system'));
  return null;
end $$;
revoke all on function public.log_change() from public, anon, authenticated;

do $$
declare t text;
begin
  for t in select unnest(array['managers','manager_categories_to_add','category_groups','categories','category_needs',
    'category_main_competitors','category_gbb_competitors','category_range_extras','products','product_specs',
    'product_placements','product_codes','product_sizes','product_selling_points','product_flyers',
    'product_competitors','competitor_prices','retailers','retailer_store_states','settings',
    'product_costs','product_sales','product_internal','online_prices','product_reviews',
    'product_review_competitors','category_reviews','retailer_sales_info','retailer_codes','retailer_net_prices',
    'price_changes','members']) loop
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.log_change()', t||'_history', t);
  end loop;
end $$;

-- ---------- saving from the board ----------
-- One call saves everything the edit form changes, all or nothing.
create or replace function public.save_product(p jsonb)
returns void language plpgsql security invoker set search_path = public as $$
declare pid text := p->>'id'; c jsonb; s jsonb; ci int := 0; si int; r jsonb; ri int := 0;
begin
  if not public.is_team() then raise exception 'Only the team can change prices.' using errcode = '42501'; end if;
  update products set list_price = (p->'price'->>'list')::numeric,
                      updated_at = coalesce(nullif(p->>'updated','')::timestamptz, now())
   where product_id = pid;
  if not found then raise exception 'Unknown product %', pid; end if;

  delete from product_competitors where product_id = pid;
  for c in select value from jsonb_array_elements(coalesce(p->'comps','[]'::jsonb)) loop
    ci := ci + 1;
    if coalesce(c->>'name','') = '' and not exists (select 1 from jsonb_array_elements(coalesce(c->'sites','[]'::jsonb)) x
        where coalesce(x->>'site','') <> '' or (x->>'p') is not null or coalesce(x->>'url','') <> '') then continue; end if;
    insert into product_competitors(product_id, competitor_no, competitor_name) values (pid, ci, coalesce(c->>'name',''));
    si := 0;
    for s in select value from jsonb_array_elements(coalesce(c->'sites','[]'::jsonb)) loop
      si := si + 1;
      if coalesce(s->>'site','') = '' and (s->>'p') is null and coalesce(s->>'url','') = '' then continue; end if;
      insert into competitor_prices(product_id, competitor_no, site_no, website, price, url, checked_on, note, both_types)
      values (pid, ci, si, coalesce(s->>'site',''), (s->>'p')::numeric, nullif(s->>'url',''), nullif(s->>'date','')::date,
              nullif(s->>'note',''), coalesce((s->>'both')::boolean, false));
    end loop;
  end loop;

  delete from online_prices where product_id = pid;
  si := 0;
  for s in select value from jsonb_array_elements(coalesce(p->'online'->'sites','[]'::jsonb)) loop
    si := si + 1;
    if coalesce(s->>'site','') = '' and (s->>'p') is null and coalesce(s->>'url','') = '' then continue; end if;
    insert into online_prices(product_id, site_no, website, price, url, checked_on, note)
    values (pid, si, coalesce(s->>'site',''), (s->>'p')::numeric, nullif(s->>'url',''), nullif(s->>'date','')::date, nullif(s->>'note',''));
  end loop;

  insert into product_costs(product_id, unit_cost, cost_source)
  values (pid, (p->'price'->>'cost')::numeric, nullif(p->'price'->>'costNote',''))
  on conflict (product_id) do update set unit_cost = excluded.unit_cost, cost_source = excluded.cost_source;

  insert into product_internal(product_id, list_note, list_source, proposed_list, notes, decision, decision_reason, decision_date)
  values (pid, nullif(p->'price'->>'listNote',''), nullif(p->>'listSrc',''), (p->'price'->>'proposed')::numeric, nullif(p->>'notes',''),
          nullif(p->'action'->>'pick',''), nullif(p->'action'->>'note',''), nullif(p->'action'->>'date','')::date)
  on conflict (product_id) do update set list_note = excluded.list_note, list_source = excluded.list_source,
    proposed_list = excluded.proposed_list, notes = excluded.notes, decision = excluded.decision,
    decision_reason = excluded.decision_reason, decision_date = excluded.decision_date;

  delete from product_reviews where product_id = pid;
  r := p->'review';
  if jsonb_typeof(r) = 'object' then
    insert into product_reviews(product_id, extra_competitors, other_notes, review_date, applied_on, updated_at)
    values (pid, nullif(r->>'add',''), nullif(r->>'other',''), nullif(r->>'date','')::date, nullif(r->'applied'->>'date','')::date,
            coalesce(nullif(r->>'updated','')::timestamptz, now()));
    for c in select value from jsonb_array_elements(coalesce(r->'comps','[]'::jsonb)) loop
      ri := ri + 1;
      insert into product_review_competitors(product_id, sort_order, competitor_name, verdict, note)
      values (pid, ri, coalesce(c->>'name',''), nullif(c->>'k',''), nullif(c->>'note',''));
    end loop;
  end if;
end $$;

create or replace function public.save_category(c jsonb)
returns void language plpgsql security invoker set search_path = public as $$
declare cid text := c->>'id'; b text; i int := 0; r jsonb := c->'review';
begin
  if not public.is_team() then raise exception 'Only the team can change categories.' using errcode = '42501'; end if;
  update categories set main_competitors_source = nullif(c->>'mainCompsRef',''), main_competitors_note = nullif(c->>'mainCompsNote','')
   where category_id = cid;
  if not found then raise exception 'Unknown category %', cid; end if;
  delete from category_main_competitors where category_id = cid;
  for b in select value from jsonb_array_elements_text(coalesce(c->'mainComps','[]'::jsonb)) loop
    i := i + 1;
    insert into category_main_competitors(category_id, sort_order, brand) values (cid, i, b);
  end loop;
  delete from category_reviews where category_id = cid;
  if jsonb_typeof(r) = 'object' then
    insert into category_reviews(category_id, gaps, other_products, focus_6_months, focus_12_months, review_date, updated_at)
    values (cid, nullif(r->>'gaps',''), nullif(r->>'other',''), nullif(r->>'f6',''), nullif(r->>'f12',''),
            nullif(r->>'date','')::date, coalesce(nullif(r->>'updated','')::timestamptz, now()));
  end if;
end $$;

create or replace function public.save_settings(s jsonb)
returns void language plpgsql security invoker set search_path = public as $$
begin
  if not public.is_team() then raise exception 'Only the team can change settings.' using errcode = '42501'; end if;
  insert into settings(settings_id, in_line_band_pct, investigate_units_down_pct, investigate_gap_pct, updated_at)
  values (1, coalesce((s->>'band')::numeric, 5), coalesce((s->>'investUnits')::numeric, 10), coalesce((s->>'investGap')::numeric, 30), now())
  on conflict (settings_id) do update set in_line_band_pct = excluded.in_line_band_pct,
    investigate_units_down_pct = excluded.investigate_units_down_pct, investigate_gap_pct = excluded.investigate_gap_pct,
    updated_at = excluded.updated_at;
end $$;

revoke all on function public.save_product(jsonb) from public, anon;
revoke all on function public.save_category(jsonb) from public, anon;
revoke all on function public.save_settings(jsonb) from public, anon;
grant execute on function public.save_product(jsonb) to authenticated;
grant execute on function public.save_category(jsonb) to authenticated;
grant execute on function public.save_settings(jsonb) to authenticated;

-- ---------- live updates for open pages ----------
do $$
declare t text;
begin
  for t in select unnest(array['categories','category_main_competitors','products','product_competitors','competitor_prices',
    'settings','product_costs','product_internal','online_prices','product_reviews','product_review_competitors',
    'category_reviews','price_changes']) loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when duplicate_object then null; when undefined_object then null;
    end;
  end loop;
end $$;

-- ---------- team-only sign-in ----------
-- Only emails on the team list (members) can create a login. Anyone else gets an error.
create or replace function public.only_team_signups()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.members m where lower(m.email) = lower(new.email)) then
    raise exception 'This email is not on the team list.';
  end if;
  return new;
end $$;
revoke all on function public.only_team_signups() from public, anon, authenticated;
drop trigger if exists only_team_signups on auth.users;
create trigger only_team_signups before insert on auth.users for each row execute function public.only_team_signups();
-- Also when a login's email is changed, and a login with no email (for example by phone) is refused (27 Nov 2026).
create or replace function public.only_team_signups()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.email is null or not exists (select 1 from public.members m where lower(m.email) = lower(new.email)) then
    raise exception 'This email is not on the team list.';
  end if;
  return new;
end $$;
revoke all on function public.only_team_signups() from public, anon, authenticated;
drop trigger if exists only_team_email_change on auth.users;
create trigger only_team_email_change before update of email on auth.users
  for each row when (new.email is distinct from old.email) execute function public.only_team_signups();

-- ---------- why people buy ----------
-- One row per reason per product (reason_no 1 to 3, ranked by the need of whoever approves the purchase).
create table public.why_people_buy (
  reason_id         bigint generated always as identity primary key,
  product_id        text not null references public.products on delete cascade,
  category_manager  text,
  category          text,
  product           text,
  reason_no         integer not null check (reason_no between 1 and 3),
  reason_title      text not null,
  feature           text,
  what_people_say   text,
  real_need         text,
  measure           text,
  status            text not null default 'Proposed' check (status in ('Proposed','Confirmed')),
  date_checked      date,
  unique (product_id, reason_no)
);

-- One row per reason per competitor product on the board. Our value and the competitor value each keep their own source.
create table public.why_people_buy_comparison (
  comparison_id           bigint generated always as identity primary key,
  reason_id               bigint not null references public.why_people_buy on delete cascade,
  product_id              text not null references public.products on delete cascade,
  reason_no               integer not null,
  competitor_product      text not null,
  our_value               text,
  competitor_value        text,
  result                  text check (result in ('Better','Same','Worse','Not proven','Not found')),
  note                    text,
  our_source_url          text,
  our_source_type         text check (our_source_type in ('Aidacare','manufacturer','retailer')),
  source_url              text,           -- competitor value source
  source_type             text check (source_type in ('Aidacare','manufacturer','retailer')),
  date_checked            date
);
create index why_people_buy_comparison_product_idx on public.why_people_buy_comparison (product_id, reason_no);

-- Sources that disagree, or values still to find. source_urls holds one URL per line.
create table public.open_checks (
  check_id     bigint generated always as identity primary key,
  product_id   text not null references public.products on delete cascade,
  product      text,
  issue        text not null,
  source_urls  text,
  resolved     boolean not null default false,
  comment      text,
  date_added   date
);
create index open_checks_product_idx on public.open_checks (product_id);

-- Where the fill-in job is up to, so it can pick up again if it stops.
create table public.why_people_buy_progress (
  product_id         text primary key references public.products on delete cascade,
  product            text,
  status             text not null default 'Not started' check (status in ('Not started','Done','Skipped')),
  reason_if_skipped  text,
  date               date
);

-- Anyone can read. Only the team (members) can add, change or delete. Every change goes to change_history.
do $$
declare t text;
begin
  foreach t in array array['why_people_buy','why_people_buy_comparison','open_checks','why_people_buy_progress'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('create policy %I on public.%I for select to anon, authenticated using (true)', t||'_read', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (public.is_team())', t||'_insert', t);
    execute format('create policy %I on public.%I for update to authenticated using (public.is_team()) with check (public.is_team())', t||'_update', t);
    execute format('create policy %I on public.%I for delete to authenticated using (public.is_team())', t||'_delete', t);
    execute format('grant select on public.%I to anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.log_change()', t||'_history', t);
  end loop;
end $$;

-- ---------- only Paula changes the board until it is approved ----------
-- is_admin: signed in with an email whose role is admin in members (Paula).
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.members m
    where lower(m.email) = lower(coalesce(auth.jwt() ->> 'email', '')) and m.role = 'admin'
  );
$$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- Add, change and delete on every board table: Paula only. Reading is unchanged.
do $$
declare t text;
begin
  foreach t in array array['managers','manager_categories_to_add','category_groups','categories','category_needs',
    'category_main_competitors','category_gbb_competitors','category_range_extras','products','product_specs',
    'product_placements','product_codes','product_sizes','product_selling_points','product_flyers',
    'product_competitors','competitor_prices','retailers','retailer_store_states','settings',
    'product_costs','product_sales','product_internal','online_prices','product_reviews',
    'product_review_competitors','category_reviews','retailer_sales_info','retailer_codes','retailer_net_prices',
    'price_changes','why_people_buy','why_people_buy_comparison','open_checks','why_people_buy_progress'] loop
    execute format('drop policy if exists %I on public.%I', t||'_insert', t);
    execute format('drop policy if exists %I on public.%I', t||'_update', t);
    execute format('drop policy if exists %I on public.%I', t||'_delete', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (public.is_admin())', t||'_insert', t);
    execute format('create policy %I on public.%I for update to authenticated using (public.is_admin()) with check (public.is_admin())', t||'_update', t);
    execute format('create policy %I on public.%I for delete to authenticated using (public.is_admin())', t||'_delete', t);
  end loop;
end $$;

-- ---------- why people buy: save a reason and its comparison rows in one go ----------
-- r = {"id": reason_id, "fields": {...}, "comps": [{"id": comparison_id, "fields": {...}}]}. Only fields sent are changed.
create or replace function public.save_why_people_buy(r jsonb)
returns void language plpgsql security invoker set search_path = public as $$
declare f jsonb := coalesce(r->'fields', '{}'::jsonb); c jsonb; g jsonb; rid bigint := (r->>'id')::bigint;
begin
  if not public.is_admin() then raise exception 'Only Paula can change the board until it is approved.' using errcode = '42501'; end if;
  update why_people_buy set
    reason_title    = case when f ? 'reason_title' then coalesce(nullif(f->>'reason_title',''), reason_title) else reason_title end,
    feature         = case when f ? 'feature' then nullif(f->>'feature','') else feature end,
    what_people_say = case when f ? 'what_people_say' then nullif(f->>'what_people_say','') else what_people_say end,
    real_need       = case when f ? 'real_need' then nullif(f->>'real_need','') else real_need end,
    measure         = case when f ? 'measure' then nullif(f->>'measure','') else measure end,
    status          = case when f ? 'status' then f->>'status' else status end,
    date_checked    = current_date
  where reason_id = rid;
  if not found then raise exception 'Unknown reason %', rid; end if;
  for c in select value from jsonb_array_elements(coalesce(r->'comps','[]'::jsonb)) loop
    g := coalesce(c->'fields','{}'::jsonb);
    update why_people_buy_comparison set
      our_value        = case when g ? 'our_value' then nullif(g->>'our_value','') else our_value end,
      competitor_value = case when g ? 'competitor_value' then nullif(g->>'competitor_value','') else competitor_value end,
      result           = case when g ? 'result' then nullif(g->>'result','') else result end,
      note             = case when g ? 'note' then nullif(g->>'note','') else note end,
      date_checked     = current_date
    where comparison_id = (c->>'id')::bigint and reason_id = rid;
    if not found then raise exception 'Unknown comparison %', c->>'id'; end if;
  end loop;
end $$;
revoke all on function public.save_why_people_buy(jsonb) from public, anon;
grant execute on function public.save_why_people_buy(jsonb) to authenticated;

-- ---------- live updates for the why people buy tables ----------
do $$
declare t text;
begin
  for t in select unnest(array['why_people_buy','why_people_buy_comparison','open_checks','why_people_buy_progress']) loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when duplicate_object then null; when undefined_object then null;
    end;
  end loop;
end $$;

-- ---------- step 2: public view, team login, Visible to sales (David Owen's steps, Paula 27 Nov 2026) ----------
-- Always team only, no switch: cost, sales, margin and our net prices to retailers.
do $$
declare t text;
begin
  foreach t in array array['product_costs','product_sales','retailer_sales_info','retailer_codes','retailer_net_prices'] loop
    execute format('drop policy if exists %I on public.%I', t||'_read', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_team())', t||'_read', t);
    execute format('revoke all on public.%I from anon', t);
  end loop;
end $$;

-- Sections with a "Visible to sales" switch. New sections start as team only.
create table if not exists public.sections (
  section_id        text primary key,
  name              text not null,
  description       text,
  table_names       text not null,              -- the tables this section covers, comma separated
  sort_order        integer not null,
  visible_to_sales  boolean not null default false,
  updated_at        timestamptz,
  updated_by        text
);
insert into public.sections (section_id, name, description, table_names, sort_order, visible_to_sales, updated_at, updated_by) values
  ('why_buy','Why people buy','Selling points, the Why people buy comparison and its open checks.','product_selling_points, why_people_buy, why_people_buy_comparison, open_checks, why_people_buy_progress',1,true,now(),'setup'),
  ('competitor_prices','Competitor prices','Competitor names, products and advertised prices.','product_competitors, competitor_prices',2,true,now(),'setup'),
  ('flyers','Flyers and brochures','Links to our product flyers and brochures.','product_flyers',3,true,now(),'setup'),
  ('online_prices','Our products on retailer websites','What retailers charge online for our products, and the online average.','online_prices',4,false,now(),'setup'),
  ('decisions','Flags and decisions','Pricing decisions, proposed LIST, LIST notes and internal notes.','product_internal',5,false,now(),'setup'),
  ('price_changes','Price change history','Price changes found by the weekly price check.','price_changes',6,false,now(),'setup'),
  ('review','Competitor and category review','Competitor review with David, and the category review notes.','product_reviews, product_review_competitors, category_reviews',7,false,now(),'setup')
on conflict (section_id) do nothing;

create or replace function public.section_visible(id text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select s.visible_to_sales from public.sections s where s.section_id = id), false);
$$;
revoke all on function public.section_visible(text) from public;
grant execute on function public.section_visible(text) to anon, authenticated;

alter table public.sections enable row level security;
revoke all on public.sections from anon, authenticated;
drop policy if exists sections_read on public.sections;
create policy sections_read on public.sections for select to anon, authenticated using (true);
grant select on public.sections to anon, authenticated;

-- Only Paula (admin) switches sections on or off, through save_sections only (Paula, 27 Nov 2026).
create or replace function public.save_sections(s jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare x jsonb;
begin
  if not public.is_admin() then raise exception 'Only Paula can change what sales see.' using errcode = '42501'; end if;
  for x in select * from jsonb_array_elements(coalesce(s->'items', '[]'::jsonb)) loop
    update public.sections set visible_to_sales = (x->>'visible')::boolean, updated_at = now(), updated_by = coalesce(auth.jwt() ->> 'email', '')
    where section_id = x->>'id' and visible_to_sales is distinct from (x->>'visible')::boolean;
  end loop;
end $$;
revoke all on function public.save_sections(jsonb) from public, anon;
grant execute on function public.save_sections(jsonb) to authenticated;

drop trigger if exists sections_history on public.sections;
create trigger sections_history after insert or update or delete on public.sections for each row execute function public.log_change();

-- Section tables: the team can always read them; anyone can when the section is visible to sales.
do $$
declare r record;
begin
  for r in select * from (values
      ('product_selling_points','why_buy'),('why_people_buy','why_buy'),('why_people_buy_comparison','why_buy'),('open_checks','why_buy'),('why_people_buy_progress','why_buy'),
      ('product_competitors','competitor_prices'),('competitor_prices','competitor_prices'),
      ('product_flyers','flyers'),('online_prices','online_prices'),('product_internal','decisions'),('price_changes','price_changes'),
      ('product_reviews','review'),('product_review_competitors','review'),('category_reviews','review')) v(t, s) loop
    execute format('drop policy if exists %I on public.%I', r.t||'_read', r.t);
    execute format('create policy %I on public.%I for select to anon, authenticated using ((select public.is_team()) or (select public.section_visible(%L)))', r.t||'_read', r.t, r.s);
    execute format('grant select on public.%I to anon', r.t);
  end loop;
end $$;

do $$ begin
  begin execute 'alter publication supabase_realtime add table public.sections'; exception when duplicate_object then null; when undefined_object then null; end;
end $$;

-- ---------- step 3: competitor review, suggestions and approval (David Owen's steps, Paula 27 Nov 2026) ----------
-- Every competitor line gets separate checks (business, product, website). A Disagree becomes a suggestion.
-- Nothing changes the live data until Paula approves the suggestion. Two review stages per product:
-- 1. the category manager who owns the category, 2. David or Luke (Agree or Change).
-- A product is confirmed when the manager review is done and David or Luke agree.

-- Who is who. members.manager_id links a login to the categories it owns; final_reviewer marks David and Luke.
alter table public.members add column if not exists manager_id text references public.managers;
alter table public.members add column if not exists final_reviewer boolean not null default false;
update public.members set manager_id = 'paula' where lower(email) = 'paula.tomazetti@aidacare.com.au';
update public.members set manager_id = 'josh' where lower(email) = 'josh.lee@aidacare.com.au';
update public.members set manager_id = 'anthony' where lower(email) = 'anthony.mason@aidacare.com.au';
update public.members set manager_id = 'luke' where lower(email) = 'luke.sedgwick@aidacare.com.au';
update public.members set final_reviewer = true where lower(email) in ('david.owen@aidacare.com.au','luke.sedgwick@aidacare.com.au');

-- Stage 1 answers. site_no 0 is the competitor itself (business and product); 1, 2, 3 are its websites.
create table if not exists public.competitor_reviews (
  product_id        text not null references public.products on delete cascade,
  competitor_no     integer not null,
  site_no           integer not null default 0,
  business_ok       text check (business_ok in ('Agree','Disagree')),
  product_ok        text check (product_ok in ('Agree','Disagree')),
  website_ok        text check (website_ok in ('Agree','Disagree')),
  correct_business  text,
  correct_product   text,
  correct_url       text,
  comment           text,
  reviewed_by       text,
  reviewed_at       timestamptz,
  primary key (product_id, competitor_no, site_no)
);

-- Review status per product.
create table if not exists public.product_review_status (
  product_id     text primary key references public.products on delete cascade,
  manager_done   boolean not null default false,
  manager_by     text,
  manager_at     timestamptz,
  final_answer   text check (final_answer in ('Agree','Change')),
  final_comment  text,
  final_by       text,
  final_at       timestamptz
);

-- Suggested changes, waiting for Paula. kind: Fix competitor, Fix website, Add competitor.
create table if not exists public.suggestions (
  suggestion_id        bigint generated always as identity primary key,
  product_id           text not null references public.products on delete cascade,
  competitor_no        integer,
  site_no              integer,
  kind                 text not null check (kind in ('Fix competitor','Fix website','Add competitor')),
  current_value        text,
  suggested_business   text,
  suggested_product    text,
  suggested_website    text,
  suggested_url        text,
  comment              text,
  suggested_by         text not null,
  suggested_at         timestamptz not null default now(),
  status               text not null default 'Pending' check (status in ('Pending','Approved','Rejected')),
  decided_by           text,
  decided_at           timestamptz,
  decision_note        text
);
create index if not exists suggestions_product_idx on public.suggestions (product_id, status);

-- Competitor list per category: website and the states where each competitor is strong. The weekly price search uses it.
alter table public.category_main_competitors add column if not exists website_url text;
alter table public.category_main_competitors add column if not exists strong_states text;   -- e.g. "NSW, VIC"

-- Read: the team always; anyone when the review section is visible to sales. Writes only through the functions below.
do $$
declare t text;
begin
  foreach t in array array['competitor_reviews','product_review_status','suggestions'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('drop policy if exists %I on public.%I', t||'_read', t);
    execute format('create policy %I on public.%I for select to anon, authenticated using ((select public.is_team()) or (select public.section_visible(%L)))', t||'_read', t, 'review');
    execute format('grant select on public.%I to anon, authenticated', t);
    execute format('drop trigger if exists %I on public.%I', t||'_history', t);
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.log_change()', t||'_history', t);
  end loop;
end $$;
update public.sections set table_names = 'competitor_reviews, product_review_status, suggestions, product_reviews, product_review_competitors, category_reviews',
  description = 'Competitor review stages, suggestions waiting for Paula, and the category review notes.' where section_id = 'review';

-- Helpers.
create or replace function public.my_email() returns text language sql stable as $$ select lower(coalesce(auth.jwt() ->> 'email', '')) $$;

create or replace function public.my_role()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('team', true, 'admin', m.role = 'admin', 'manager_id', m.manager_id, 'final_reviewer', m.final_reviewer, 'name', m.name)
    from public.members m where lower(m.email) = public.my_email()), jsonb_build_object('team', false));
$$;
revoke all on function public.my_role() from public;
grant execute on function public.my_role() to anon, authenticated;

create or replace function public.owns_product(pid text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin() or exists (
    select 1 from public.products p join public.categories c on c.category_id = p.category_id
    join public.members m on m.manager_id = c.manager_id
    where p.product_id = pid and lower(m.email) = public.my_email());
$$;
revoke all on function public.owns_product(text) from public;
grant execute on function public.owns_product(text) to anon, authenticated;

-- Stage 1: save one line. r = {product_id, competitor_no, site_no, business_ok, product_ok, website_ok, correct_business,
-- correct_product, correct_url, comment}. A Disagree with a correction becomes (or updates) a pending suggestion.
create or replace function public.save_competitor_check(r jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare pid text := r->>'product_id'; cno int := (r->>'competitor_no')::int; sno int := coalesce((r->>'site_no')::int, 0);
        cname text; csite text; curl text; me text := public.my_email(); want boolean; k text;
begin
  if not public.owns_product(pid) then raise exception 'Only the category manager for this product, or Paula, can review it.' using errcode = '42501'; end if;
  select competitor_name into cname from product_competitors where product_id = pid and competitor_no = cno;
  if cname is null then raise exception 'Unknown competitor % for %', cno, pid; end if;
  if sno > 0 then select website, url into csite, curl from competitor_prices where product_id = pid and competitor_no = cno and site_no = sno;
    if not found then raise exception 'Unknown website % for competitor %', sno, cno; end if; end if;
  insert into competitor_reviews(product_id, competitor_no, site_no, business_ok, product_ok, website_ok, correct_business, correct_product, correct_url, comment, reviewed_by, reviewed_at)
  values (pid, cno, sno, nullif(r->>'business_ok',''), nullif(r->>'product_ok',''), nullif(r->>'website_ok',''), nullif(trim(r->>'correct_business'),''),
          nullif(trim(r->>'correct_product'),''), nullif(trim(r->>'correct_url'),''), nullif(trim(r->>'comment'),''), me, now())
  on conflict (product_id, competitor_no, site_no) do update set business_ok = excluded.business_ok, product_ok = excluded.product_ok,
    website_ok = excluded.website_ok, correct_business = excluded.correct_business, correct_product = excluded.correct_product,
    correct_url = excluded.correct_url, comment = excluded.comment, reviewed_by = excluded.reviewed_by, reviewed_at = excluded.reviewed_at;
  k := case when sno = 0 then 'Fix competitor' else 'Fix website' end;
  want := case when sno = 0 then (r->>'business_ok' = 'Disagree' or r->>'product_ok' = 'Disagree') else r->>'website_ok' = 'Disagree' end;
  if want then
    update suggestions set suggested_business = nullif(trim(r->>'correct_business'),''), suggested_product = nullif(trim(r->>'correct_product'),''),
      suggested_website = case when sno > 0 then nullif(trim(r->>'correct_business'),'') end, suggested_url = nullif(trim(r->>'correct_url'),''),
      comment = nullif(trim(r->>'comment'),''), suggested_by = me, suggested_at = now()
    where product_id = pid and competitor_no = cno and site_no = sno and kind = k and status = 'Pending';
    if not found then
      insert into suggestions(product_id, competitor_no, site_no, kind, current_value, suggested_business, suggested_product, suggested_website, suggested_url, comment, suggested_by)
      values (pid, cno, sno, k, case when sno = 0 then cname else concat_ws(' ', csite, curl) end,
        case when sno = 0 then nullif(trim(r->>'correct_business'),'') end, nullif(trim(r->>'correct_product'),''),
        case when sno > 0 then nullif(trim(r->>'correct_business'),'') end, nullif(trim(r->>'correct_url'),''), nullif(trim(r->>'comment'),''), me);
    end if;
  else
    delete from suggestions where product_id = pid and competitor_no = cno and site_no = sno and kind = k and status = 'Pending';
  end if;
  update product_review_status set manager_done = false, manager_by = null, manager_at = null where product_id = pid and manager_done;
end $$;
revoke all on function public.save_competitor_check(jsonb) from public, anon;
grant execute on function public.save_competitor_check(jsonb) to authenticated;

-- Any team member can suggest another competitor product for any product.
create or replace function public.suggest_competitor(r jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_team() then raise exception 'Sign in with a team email to suggest a competitor.' using errcode = '42501'; end if;
  if not exists (select 1 from products where product_id = r->>'product_id') then raise exception 'Unknown product'; end if;
  if coalesce(trim(r->>'product'),'') = '' then raise exception 'Name the competitor product.'; end if;
  insert into suggestions(product_id, kind, suggested_business, suggested_product, suggested_website, suggested_url, comment, suggested_by)
  values (r->>'product_id', 'Add competitor', nullif(trim(r->>'business'),''), trim(r->>'product'), nullif(trim(r->>'website'),''),
          nullif(trim(r->>'url'),''), nullif(trim(r->>'comment'),''), public.my_email());
end $$;
revoke all on function public.suggest_competitor(jsonb) from public, anon;
grant execute on function public.suggest_competitor(jsonb) to authenticated;

-- Stage 1 done (or reopened) by the category manager.
create or replace function public.set_manager_review(pid text, done boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.owns_product(pid) then raise exception 'Only the category manager for this product, or Paula, can do this.' using errcode = '42501'; end if;
  insert into product_review_status(product_id, manager_done, manager_by, manager_at)
  values (pid, done, case when done then public.my_email() end, case when done then now() end)
  on conflict (product_id) do update set manager_done = excluded.manager_done, manager_by = excluded.manager_by, manager_at = excluded.manager_at;
end $$;
revoke all on function public.set_manager_review(text, boolean) from public, anon;
grant execute on function public.set_manager_review(text, boolean) to authenticated;

-- Stage 2: David or Luke (or Paula) answer Agree or Change.
create or replace function public.set_final_review(pid text, answer text, note text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not (public.is_admin() or exists (select 1 from members m where lower(m.email) = public.my_email() and m.final_reviewer)) then
    raise exception 'Only David, Luke or Paula can give the final review.' using errcode = '42501'; end if;
  if answer is not null and answer not in ('Agree','Change') then raise exception 'Answer Agree or Change.'; end if;
  if answer = 'Change' and coalesce(trim(note),'') = '' then raise exception 'Say what to change.'; end if;
  insert into product_review_status(product_id, final_answer, final_comment, final_by, final_at)
  values (pid, answer, nullif(trim(note),''), case when answer is not null then public.my_email() end, case when answer is not null then now() end)
  on conflict (product_id) do update set final_answer = excluded.final_answer, final_comment = excluded.final_comment,
    final_by = excluded.final_by, final_at = excluded.final_at;
end $$;
revoke all on function public.set_final_review(text, text, text) from public, anon;
grant execute on function public.set_final_review(text, text, text) to authenticated;

-- Paula approves or rejects. On approve she can adjust the final values; the live data changes only here.
-- d = {id, approve, name, website, url, note}
create or replace function public.decide_suggestion(d jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare s suggestions; nm text := nullif(trim(d->>'name'),''); ws text := nullif(trim(d->>'website'),''); u text := nullif(trim(d->>'url'),''); nxt int;
begin
  if not public.is_admin() then raise exception 'Only Paula approves suggestions.' using errcode = '42501'; end if;
  select * into s from suggestions where suggestion_id = (d->>'id')::bigint for update;
  if not found then raise exception 'Unknown suggestion'; end if;
  if s.status <> 'Pending' then raise exception 'This suggestion was already decided.'; end if;
  if coalesce((d->>'approve')::boolean, false) then
    if s.kind = 'Fix competitor' then
      if nm is null then raise exception 'Give the competitor product name.'; end if;
      update product_competitors set competitor_name = nm where product_id = s.product_id and competitor_no = s.competitor_no;
    elsif s.kind = 'Fix website' then
      update competitor_prices set website = coalesce(ws, website), url = coalesce(u, url),
        note = concat_ws('. ', nullif(note,''), 'Website changed on review ' || to_char(current_date, 'DD Mon YYYY') || ', check the price')
      where product_id = s.product_id and competitor_no = s.competitor_no and site_no = s.site_no;
    else
      if nm is null then raise exception 'Give the competitor product name.'; end if;
      select coalesce(max(competitor_no), 0) + 1 into nxt from product_competitors where product_id = s.product_id;
      insert into product_competitors(product_id, competitor_no, competitor_name) values (s.product_id, nxt, nm);
      if ws is not null or u is not null then
        insert into competitor_prices(product_id, competitor_no, site_no, website, url, note)
        values (s.product_id, nxt, 1, coalesce(ws, ''), u, 'Added on review, price to check');
      end if;
    end if;
  end if;
  update suggestions set status = case when coalesce((d->>'approve')::boolean, false) then 'Approved' else 'Rejected' end,
    decided_by = public.my_email(), decided_at = now(), decision_note = nullif(trim(d->>'note'),'')
  where suggestion_id = s.suggestion_id;
end $$;
revoke all on function public.decide_suggestion(jsonb) from public, anon;
grant execute on function public.decide_suggestion(jsonb) to authenticated;

-- Paula edits the competitor list of a category: c = {id, items: [{brand, url, states}]}.
create or replace function public.save_competitor_list(c jsonb)
returns void language plpgsql security invoker set search_path = public as $$
declare x jsonb; i int := 0;
begin
  if not public.is_admin() then raise exception 'Only Paula changes the competitor list.' using errcode = '42501'; end if;
  if not exists (select 1 from categories where category_id = c->>'id') then raise exception 'Unknown category'; end if;
  delete from category_main_competitors where category_id = c->>'id';
  for x in select value from jsonb_array_elements(coalesce(c->'items','[]'::jsonb)) loop
    if coalesce(trim(x->>'brand'),'') = '' then continue; end if;
    i := i + 1;
    insert into category_main_competitors(category_id, sort_order, brand, website_url, strong_states)
    values (c->>'id', i, trim(x->>'brand'), nullif(trim(x->>'url'),''), nullif(trim(x->>'states'),''));
  end loop;
end $$;
revoke all on function public.save_competitor_list(jsonb) from public, anon;
grant execute on function public.save_competitor_list(jsonb) to authenticated;

-- save_category keeps each brand's website and states when the brand names are saved again.
create or replace function public.save_category(c jsonb)
returns void language plpgsql security invoker set search_path = public as $$
declare cid text := c->>'id'; b text; i int := 0; r jsonb := c->'review'; old jsonb;
begin
  if not public.is_team() then raise exception 'Only the team can change categories.' using errcode = '42501'; end if;
  update categories set main_competitors_source = nullif(c->>'mainCompsRef',''), main_competitors_note = nullif(c->>'mainCompsNote','')
   where category_id = cid;
  if not found then raise exception 'Unknown category %', cid; end if;
  select coalesce(jsonb_object_agg(lower(brand), jsonb_build_object('u', website_url, 's', strong_states)), '{}'::jsonb) into old
    from category_main_competitors where category_id = cid;
  delete from category_main_competitors where category_id = cid;
  for b in select value from jsonb_array_elements_text(coalesce(c->'mainComps','[]'::jsonb)) loop
    i := i + 1;
    insert into category_main_competitors(category_id, sort_order, brand, website_url, strong_states)
    values (cid, i, b, old->lower(b)->>'u', old->lower(b)->>'s');
  end loop;
  delete from category_reviews where category_id = cid;
  if jsonb_typeof(r) = 'object' then
    insert into category_reviews(category_id, gaps, other_products, focus_6_months, focus_12_months, review_date, updated_at)
    values (cid, nullif(r->>'gaps',''), nullif(r->>'other',''), nullif(r->>'f6',''), nullif(r->>'f12',''),
            nullif(r->>'date','')::date, coalesce(nullif(r->>'updated','')::timestamptz, now()));
  end if;
end $$;

do $$
declare t text;
begin
  foreach t in array array['competitor_reviews','product_review_status','suggestions'] loop
    begin execute format('alter publication supabase_realtime add table public.%I', t); exception when duplicate_object then null; when undefined_object then null; end;
  end loop;
end $$;

-- ---------- step 6: prices by state, price history and change flags (David Owen's steps, Paula 27 Nov 2026) ----------
-- Every weekly check adds rows here. Rows are never updated or deleted: the latest check is the current price.
-- The weekly search rules and columns are in docs/weekly-price-search.md.
create table if not exists public.competitor_price_history (
  history_id          bigint generated always as identity primary key,
  check_date          date not null,
  product_id          text not null references public.products on delete cascade,
  competitor_no       integer,                 -- the competitor slot on the board, when known
  competitor_product  text not null,
  website             text not null,
  url                 text,
  state               text not null check (state in ('NSW','VIC','QLD','SA','WA','TAS','ACT','NT')),
  postcode            text,                    -- postcode used for the delivered price, e.g. 2001, 3001, 4001
  product_price       numeric,                 -- GST-free, as advertised
  freight             numeric,
  delivered_price     numeric,                 -- product price plus freight
  found               boolean not null default true,   -- false: "Not found", never estimated
  note                text,
  created_at          timestamptz not null default now()
);
create index if not exists competitor_price_history_product_idx on public.competitor_price_history (product_id, check_date desc);

-- Read like competitor prices (Visible to sales switch). Only Paula, or the price search with the service key, adds rows.
-- No update or delete is granted to anyone through the API.
alter table public.competitor_price_history enable row level security;
revoke all on public.competitor_price_history from anon, authenticated;
drop policy if exists competitor_price_history_read on public.competitor_price_history;
create policy competitor_price_history_read on public.competitor_price_history for select to anon, authenticated
  using ((select public.is_team()) or (select public.section_visible('competitor_prices')));
drop policy if exists competitor_price_history_insert on public.competitor_price_history;
create policy competitor_price_history_insert on public.competitor_price_history for insert to authenticated with check (public.is_admin());
grant select on public.competitor_price_history to anon, authenticated;
grant insert on public.competitor_price_history to authenticated;
update public.sections set table_names = 'product_competitors, competitor_prices, competitor_price_history',
  description = 'Competitor names, products, advertised prices, and delivered prices by state.' where section_id = 'competitor_prices';

-- What changed since the last check: price, freight, specs, features, range, or a new competitor product.
alter table public.price_changes add column if not exists change_type text not null default 'Price';
alter table public.price_changes drop constraint if exists price_changes_change_type_check;
alter table public.price_changes add constraint price_changes_change_type_check check (change_type in ('Price','Freight','Specs','Features','Range','New product'));
alter table public.price_changes add column if not exists detail text;   -- what changed, in plain words
alter table public.price_changes add column if not exists state text;

do $$ begin
  begin execute 'alter publication supabase_realtime add table public.competitor_price_history'; exception when duplicate_object then null; when undefined_object then null; end;
end $$;

-- ---------- steps 4 and 5: sales coverage and our internal prices (David Owen's steps, Paula 27 Nov 2026) ----------
-- Always team only: no Visible to sales switch. Loaded from Paula's exports; see docs/data-uploads.md.
create table if not exists public.data_uploads (
  upload_id    bigint generated always as identity primary key,
  dataset      text not null check (dataset in ('Cadence sales by SKU','GP item prices','GP price levels','Average sell price')),
  source_file  text,
  period_from  date,
  period_to    date,
  date_pulled  date,
  row_count    integer,
  channels     text,          -- average sell price: which channels are included
  uploaded_at  timestamptz not null default now(),
  uploaded_by  text
);
create table if not exists public.sales_by_sku (
  row_id            bigint generated always as identity primary key,
  upload_id         bigint references public.data_uploads on delete cascade,
  sku               text not null,
  description       text,
  cadence_category  text,
  period_from       date,
  period_to         date,
  revenue           numeric,
  margin            numeric,      -- gross profit in dollars
  units             integer
);
create index if not exists sales_by_sku_sku_idx on public.sales_by_sku (sku);
create table if not exists public.gp_item_prices (
  row_id       bigint generated always as identity primary key,
  upload_id    bigint references public.data_uploads on delete cascade,
  sku          text not null,
  description  text,
  gp_category  text,
  cost         numeric,
  landed_cost  numeric,
  list_price   numeric,
  date_pulled  date
);
create index if not exists gp_item_prices_sku_idx on public.gp_item_prices (sku);
create table if not exists public.gp_price_levels (
  row_id       bigint generated always as identity primary key,
  upload_id    bigint references public.data_uploads on delete cascade,
  sku          text not null,
  level        text not null check (level in ('A','B','C','D','P1')),
  price        numeric,
  date_pulled  date
);
create index if not exists gp_price_levels_sku_idx on public.gp_price_levels (sku);
create table if not exists public.average_sell_prices (
  row_id              bigint generated always as identity primary key,
  upload_id           bigint references public.data_uploads on delete cascade,
  sku                 text not null,
  average_sell_price  numeric,
  units               integer,
  date_from           date,
  date_to             date,
  channels            text
);
create index if not exists average_sell_prices_sku_idx on public.average_sell_prices (sku);
do $$
declare t text;
begin
  foreach t in array array['data_uploads','sales_by_sku','gp_item_prices','gp_price_levels','average_sell_prices'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('drop policy if exists %I on public.%I', t||'_read', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_team())', t||'_read', t);
    execute format('drop policy if exists %I on public.%I', t||'_insert', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (public.is_admin())', t||'_insert', t);
    execute format('drop policy if exists %I on public.%I', t||'_delete', t);
    execute format('create policy %I on public.%I for delete to authenticated using (public.is_admin())', t||'_delete', t);
    execute format('grant select, insert, delete on public.%I to authenticated', t);
  end loop;
end $$;
drop trigger if exists data_uploads_history on public.data_uploads;
create trigger data_uploads_history after insert or update or delete on public.data_uploads for each row execute function public.log_change();

-- ---------- old storage ----------
-- legacy_docs and legacy_docs_history hold the data as it was before 27 Nov 2026 (one table of bundled records).
-- Kept as a backup only, with no access through the API. Safe to delete once the new tables are confirmed.

-- ============================================================
-- Security fixes (Paula, 29 Nov 2026).
-- 1. A team email can create a login only while Paula has opened sign-up for that person (30 minutes, one use).
alter table public.members add column if not exists signup_open_until timestamptz;

create or replace function public.only_team_signups()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.email is null or not exists (
       select 1 from public.members m
       where lower(m.email) = lower(new.email)
         and m.signup_open_until is not null and m.signup_open_until > now()) then
    raise exception 'Sign-up for this email is not open. Ask Paula to open it.';
  end if;
  update public.members set signup_open_until = null where lower(email) = lower(new.email);
  return new;
end $$;

-- Paula opens sign-up for one team member.
create or replace function public.open_signup(p_email text, p_minutes int default 30)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare t timestamptz;
begin
  if not public.is_admin() then raise exception 'Only Paula can open sign-up.' using errcode = '42501'; end if;
  if not exists (select 1 from public.members where lower(email) = lower(p_email)) then raise exception 'This email is not on the team list.'; end if;
  if exists (select 1 from auth.users where lower(email) = lower(p_email)) then raise exception 'This person already has a login.'; end if;
  t := now() + make_interval(mins => least(greatest(coalesce(p_minutes,30),5),60));
  update public.members set signup_open_until = t where lower(email) = lower(p_email);
  return t;
end $$;

-- Paula sees who has a login, and whose sign-up is open.
create or replace function public.team_logins()
returns table(email text, name text, has_login boolean, signup_open_until timestamptz)
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Only Paula can see this.' using errcode = '42501'; end if;
  return query select m.email, m.name,
    exists (select 1 from auth.users u where lower(u.email) = lower(m.email)),
    case when m.signup_open_until > now() then m.signup_open_until end
  from public.members m order by m.name;
end $$;

revoke all on function public.open_signup(text, int) from public, anon;
revoke all on function public.team_logins() from public, anon;
grant execute on function public.open_signup(text, int) to authenticated;
grant execute on function public.team_logins() to authenticated;

-- 2. Fixed search path (Supabase advisor).
alter function public.my_email() set search_path = public;

-- ============================================================
-- SWOT for each product, and later each category (Paula, 29 Nov 2026). Applied as migration swot_per_product.
-- Tables swot_entries and swot_points, reviewer flag members.swot_reviewer (Paula and Luke), section 'swot' (starts off),
-- functions my_name, swot_item_ok, save_swot_point, set_swot_status, and my_role now returns swot_reviewer.
-- Read: team always; visitors only reviewed SWOTs while the section is on. Writes only through the two functions.
-- Category SWOT (29 Nov 2026), migration swot_category: table swot_competitors (scope, item_id, row_no 1 to 4, company, website,
-- product, reason_1 to reason_3), function save_swot_competitor, and set_swot_status also requires our best seller and one
-- competitor product for a category. Same read rules as the other SWOT tables.
-- Actions and projects (29 Nov 2026), migration actions_and_projects: table actions, function save_action, section 'actions' (starts off).
-- Read: team always, visitors only while the section is on. Writes only through save_action (team; fields checked).

-- ---------- Edit product (Paula, 30 Nov 2026) ----------
-- The category manager who owns a category (members.manager_id = categories.manager_id) and Paula (admin) keep their
-- products' Overview and Why people buy up to date. Changes go live straight away.
-- The table write rules stay closed (Paula only). Owners save only through save_product_info, which checks in the
-- database who is saving and changes only these fields. It never touches list_price, size prices, costs, competitor
-- prices, placements, discontinued or any team-only table. Every change goes to change_history through the
-- existing triggers.

-- "Last edited by" for each product section. Written only by save_product_info. Names, never emails.
create table if not exists public.product_section_edits (
  product_id  text not null references public.products on delete cascade,
  section     text not null check (section in ('overview','why_buy','education')),
  edited_by   text not null,
  edited_at   timestamptz not null default now(),
  primary key (product_id, section)
);
alter table public.product_section_edits enable row level security;
revoke all on public.product_section_edits from anon, authenticated;
drop policy if exists product_section_edits_read on public.product_section_edits;
create policy product_section_edits_read on public.product_section_edits for select to anon, authenticated
  using (section = 'overview' or (select public.is_team()) or (select public.section_visible('why_buy')));
grant select on public.product_section_edits to anon, authenticated;

-- True for Paula, and for the category manager who owns the product's category.
create or replace function public.can_edit_product(p_product_id text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin() or exists (
    select 1
    from public.products p
    join public.categories c on c.category_id = p.category_id
    join public.members m on m.manager_id = c.manager_id
    where p.product_id = p_product_id
      and m.manager_id is not null
      and lower(m.email) = public.my_email()
      and public.my_email() <> '');
$$;
revoke all on function public.can_edit_product(text) from public, anon;
grant execute on function public.can_edit_product(text) to authenticated;

-- Internal: bring a simple product list (specs, codes, selling points, flyers) to the new values, line by line,
-- so change_history keeps one clear old and new value per line. Returns the number of rows changed.
create or replace function public.sync_product_list(p_table text, p_order text, p_col text, p_product_id text, p_vals text[])
returns integer language plpgsql set search_path = public as $$
declare old_vals text[]; i int; n int := 0; c int; k int := coalesce(array_length(p_vals, 1), 0); m int;
begin
  if p_table not in ('product_specs','product_codes','product_selling_points','product_flyers') then
    raise exception 'Unknown list %', p_table;
  end if;
  execute format('select coalesce(array_agg(%I order by %I), ''{}'') from public.%I where product_id = $1', p_col, p_order, p_table)
    into old_vals using p_product_id;
  m := coalesce(array_length(old_vals, 1), 0);
  -- Renumber the existing lines 1, 2, 3 first if they have gaps, so each line lands on its own number.
  i := 0;
  for c in execute format('select %I from public.%I where product_id = $1 order by %I', p_order, p_table, p_order) using p_product_id loop
    i := i + 1;
    if c <> i then execute format('update public.%I set %I = $2 where product_id = $1 and %I = $3', p_table, p_order, p_order) using p_product_id, i, c; end if;
  end loop;
  for i in 1 .. greatest(k, m) loop
    if i <= k and i <= m then
      if old_vals[i] is distinct from p_vals[i] then
        execute format('update public.%I set %I = $3 where product_id = $1 and %I = $2', p_table, p_col, p_order) using p_product_id, i, p_vals[i];
        n := n + 1;
      end if;
    elsif i <= k then
      execute format('insert into public.%I (product_id, %I, %I) values ($1, $2, $3)', p_table, p_order, p_col) using p_product_id, i, p_vals[i];
      n := n + 1;
    else
      execute format('delete from public.%I where product_id = $1 and %I = $2', p_table, p_order) using p_product_id, i;
      get diagnostics c = row_count; n := n + c;
    end if;
  end loop;
  return n;
end $$;
revoke all on function public.sync_product_list(text, text, text, text, text[]) from public, anon, authenticated;

-- Internal: clean text. Empty becomes null. Too long is refused.
create or replace function public.clean_text(v text, max_len int, label text)
returns text language plpgsql immutable as $$
declare t text := nullif(btrim(regexp_replace(coalesce(v, ''), '[\r\n\t]+', ' ', 'g')), '');
begin
  if t is not null and length(t) > max_len then raise exception '% is too long (% characters at most).', label, max_len; end if;
  return t;
end $$;
revoke all on function public.clean_text(text, int, text) from public, anon, authenticated;

-- Internal: a web link must start with http:// or https:// and have no spaces.
create or replace function public.clean_url(v text, label text)
returns text language plpgsql immutable as $$
declare t text := public.clean_text(v, 500, label);
begin
  if t is not null and t !~* '^https?://[^\s<>"]+$' then raise exception '% must be a web link starting with https://', label; end if;
  return t;
end $$;
revoke all on function public.clean_url(text, text) from public, anon, authenticated;

-- The one save for Edit product. p_section is 'overview', 'why_buy' or 'education'. Only the keys sent are changed.
-- overview: name, status, replacement, flag, specs[], codes[], points[], flyers[], sizes_note, sizes[{sort_order, item_codes}]
-- why_buy:  reasons[{id, reason_title, feature, what_people_say, real_need, measure, status,
--             comps[{id, competitor_product, our_value, competitor_value, result, note, our_source_url, our_source_type, source_url, source_type}]}]
-- education: why_we_make_it, how_we_help, what_makes_us_different, status (Proposed or Confirmed); 500 characters each
create or replace function public.save_product_info(p_product_id text, p_section text, p_data jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  d jsonb := coalesce(p_data, '{}'::jsonb);
  who text; n int := 0; c int; v text; arr text[]; x jsonb; y jsonb; i int;
  prod public.products%rowtype; cat_name text; mgr_name text;
  keep bigint[] := '{}'; kept_c bigint[]; rid bigint; cid bigint; k int; no int;
  r_old public.why_people_buy%rowtype; c_old public.why_people_buy_comparison%rowtype;
  rt text; ft text; sy text; nd text; ms text; st text;
  e_why text; e_how text; e_diff text; e_st text; e_new boolean;
  cp text; ov text; cv text; rs text; nt text; ou text; ot text; su text; sty text;
  at timestamptz := now();
begin
  if not public.can_edit_product(p_product_id) then
    raise exception 'Only Paula or the category manager who owns this product can change it.' using errcode = '42501';
  end if;
  select * into prod from public.products where product_id = p_product_id;
  if not found then raise exception 'Unknown product %', p_product_id; end if;
  if jsonb_typeof(d) <> 'object' then raise exception 'Nothing to save.'; end if;
  select name into who from public.members where lower(email) = public.my_email();
  who := coalesce(who, 'Team');

  if p_section = 'overview' then
    if d ? 'name' then
      v := public.clean_text(d->>'name', 120, 'Name');
      if v is null then raise exception 'The product needs a name.'; end if;
      update public.products set name = v where product_id = p_product_id and name is distinct from v;
      get diagnostics c = row_count; n := n + c;
      if c > 0 then
        update public.why_people_buy set product = v where product_id = p_product_id and product is distinct from v;
        update public.open_checks set product = v where product_id = p_product_id and product is distinct from v;
        update public.why_people_buy_progress set product = v where product_id = p_product_id and product is distinct from v;
      end if;
    end if;
    if d ? 'status' then
      v := public.clean_text(d->>'status', 200, 'Status note');
      update public.products set status = v where product_id = p_product_id and status is distinct from v;
      get diagnostics c = row_count; n := n + c;
    end if;
    if d ? 'replacement' then
      v := public.clean_text(d->>'replacement', 200, 'Replacement');
      update public.products set replacement = v where product_id = p_product_id and replacement is distinct from v;
      get diagnostics c = row_count; n := n + c;
    end if;
    if d ? 'flag' then
      v := public.clean_text(d->>'flag', 120, 'Flag');
      update public.products set flag = v where product_id = p_product_id and flag is distinct from v;
      get diagnostics c = row_count; n := n + c;
    end if;
    if d ? 'specs' then
      select coalesce(array_agg(t order by o), '{}') into arr
        from (select public.clean_text(e, 300, 'Spec') t, o from jsonb_array_elements_text(coalesce(d->'specs','[]')) with ordinality j(e, o)) s where t is not null;
      if coalesce(array_length(arr, 1), 0) > 40 then raise exception 'Up to 40 spec lines.'; end if;
      n := n + public.sync_product_list('product_specs', 'line_no', 'spec', p_product_id, arr);
    end if;
    if d ? 'codes' then
      select coalesce(array_agg(t order by o), '{}') into arr
        from (select public.clean_text(e, 60, 'Product code') t, o from jsonb_array_elements_text(coalesce(d->'codes','[]')) with ordinality j(e, o)) s where t is not null;
      if coalesce(array_length(arr, 1), 0) > 200 then raise exception 'Up to 200 product codes.'; end if;
      n := n + public.sync_product_list('product_codes', 'sort_order', 'item_code', p_product_id, arr);
    end if;
    if d ? 'points' then
      select coalesce(array_agg(t order by o), '{}') into arr
        from (select public.clean_text(e, 400, 'Selling point') t, o from jsonb_array_elements_text(coalesce(d->'points','[]')) with ordinality j(e, o)) s where t is not null;
      if coalesce(array_length(arr, 1), 0) > 10 then raise exception 'Up to 10 selling points.'; end if;
      n := n + public.sync_product_list('product_selling_points', 'sort_order', 'point', p_product_id, arr);
    end if;
    if d ? 'flyers' then
      select coalesce(array_agg(t order by o), '{}') into arr
        from (select public.clean_url(e, 'Flyer link') t, o from jsonb_array_elements_text(coalesce(d->'flyers','[]')) with ordinality j(e, o)) s where t is not null;
      if coalesce(array_length(arr, 1), 0) > 10 then raise exception 'Up to 10 flyer links.'; end if;
      n := n + public.sync_product_list('product_flyers', 'sort_order', 'url', p_product_id, arr);
    end if;
    if d ? 'sizes_note' then
      v := public.clean_text(d->>'sizes_note', 300, 'Sizes note');
      update public.products set sizes_note = v where product_id = p_product_id and sizes_note is distinct from v;
      get diagnostics c = row_count; n := n + c;
    end if;
    -- Sizes: only the item codes of sizes that already exist. Adding or removing a size, its size code and its
    -- price stay with Paula, because each size carries a LIST price.
    for x in select value from jsonb_array_elements(coalesce(d->'sizes','[]')) loop
      v := public.clean_text(x->>'item_codes', 300, 'Size item codes');
      update public.product_sizes set item_codes = v
       where product_id = p_product_id and sort_order = (x->>'sort_order')::int and item_codes is distinct from v;
      get diagnostics c = row_count; n := n + c;
    end loop;

  elsif p_section = 'why_buy' then
    if not (d ? 'reasons') then raise exception 'Nothing to save.'; end if;
    if jsonb_array_length(coalesce(d->'reasons','[]')) > 3 then raise exception 'Up to 3 reasons for each product.'; end if;
    -- Every reason id sent must belong to this product.
    for x in select value from jsonb_array_elements(d->'reasons') loop
      if nullif(x->>'id','') is not null then
        rid := (x->>'id')::bigint;
        if not exists (select 1 from public.why_people_buy where reason_id = rid and product_id = p_product_id) then
          raise exception 'Reason % is not on this product.', rid;
        end if;
        keep := keep || rid;
      end if;
    end loop;
    -- Reasons taken out of the list are removed, with their comparison rows.
    delete from public.why_people_buy where product_id = p_product_id and not (reason_id = any(keep));
    get diagnostics c = row_count; n := n + c;
    -- Close any gaps (1, 3 becomes 1, 2), keeping the order.
    k := 0;
    for rid in select reason_id from public.why_people_buy where product_id = p_product_id order by reason_no loop
      k := k + 1;
      update public.why_people_buy set reason_no = k where reason_id = rid and reason_no <> k;
      update public.why_people_buy_comparison set reason_no = k where reason_id = rid and reason_no <> k;
    end loop;
    select c2.name, coalesce(mg.name, c2.owner_name) into cat_name, mgr_name
      from public.categories c2 left join public.managers mg on mg.manager_id = c2.manager_id where c2.category_id = prod.category_id;

    for x in select value from jsonb_array_elements(d->'reasons') loop
      r_old := null;
      if nullif(x->>'id','') is not null then
        select * into r_old from public.why_people_buy where reason_id = (x->>'id')::bigint;
      end if;
      -- A field that is not sent keeps its value.
      rt := case when x ? 'reason_title' then public.clean_text(x->>'reason_title', 160, 'Reason') else r_old.reason_title end;
      if rt is null then raise exception 'Each reason needs a title.'; end if;
      ft := case when x ? 'feature' then public.clean_text(x->>'feature', 1000, 'Feature') else r_old.feature end;
      sy := case when x ? 'what_people_say' then public.clean_text(x->>'what_people_say', 1000, 'What people say') else r_old.what_people_say end;
      nd := case when x ? 'real_need' then public.clean_text(x->>'real_need', 1500, 'Real need') else r_old.real_need end;
      ms := case when x ? 'measure' then public.clean_text(x->>'measure', 1000, 'Measure') else r_old.measure end;
      st := coalesce(case when x ? 'status' then public.clean_text(x->>'status', 20, 'Status') else r_old.status end, 'Proposed');
      if st not in ('Proposed','Confirmed') then raise exception 'Status must be Proposed or Confirmed.'; end if;
      if nullif(x->>'id','') is not null then
        rid := (x->>'id')::bigint;
        update public.why_people_buy set reason_title = rt, feature = ft, what_people_say = sy, real_need = nd, measure = ms,
               status = st, date_checked = current_date
         where reason_id = rid
           and (reason_title, feature, what_people_say, real_need, measure, status)
               is distinct from (rt, ft, sy, nd, ms, st);
        get diagnostics c = row_count; n := n + c;
        no := r_old.reason_no;
      else
        select coalesce(max(reason_no), 0) + 1 into no from public.why_people_buy where product_id = p_product_id;
        insert into public.why_people_buy (product_id, category_manager, category, product, reason_no, reason_title, feature,
               what_people_say, real_need, measure, status, date_checked)
        values (p_product_id, mgr_name, cat_name, prod.name, no, rt, ft, sy, nd, ms, st, current_date)
        returning reason_id into rid;
        n := n + 1;
      end if;

      if jsonb_array_length(coalesce(x->'comps','[]')) > 10 then raise exception 'Up to 10 comparison rows for each reason.'; end if;
      kept_c := '{}';
      for y in select value from jsonb_array_elements(coalesce(x->'comps','[]')) loop
        if nullif(y->>'id','') is not null then
          cid := (y->>'id')::bigint;
          if not exists (select 1 from public.why_people_buy_comparison where comparison_id = cid and reason_id = rid) then
            raise exception 'Comparison row % is not on this reason.', cid;
          end if;
          kept_c := kept_c || cid;
        end if;
      end loop;
      delete from public.why_people_buy_comparison where reason_id = rid and not (comparison_id = any(kept_c));
      get diagnostics c = row_count; n := n + c;

      for y in select value from jsonb_array_elements(coalesce(x->'comps','[]')) loop
        c_old := null;
        if nullif(y->>'id','') is not null then
          select * into c_old from public.why_people_buy_comparison where comparison_id = (y->>'id')::bigint;
        end if;
        cp := case when y ? 'competitor_product' then public.clean_text(y->>'competitor_product', 200, 'Competitor product') else c_old.competitor_product end;
        if cp is null then raise exception 'Each comparison row needs a competitor product.'; end if;
        ov := case when y ? 'our_value' then public.clean_text(y->>'our_value', 1000, 'Our value') else c_old.our_value end;
        cv := case when y ? 'competitor_value' then public.clean_text(y->>'competitor_value', 1000, 'Competitor value') else c_old.competitor_value end;
        rs := case when y ? 'result' then public.clean_text(y->>'result', 20, 'Result') else c_old.result end;
        if rs is not null and rs not in ('Better','Same','Worse','Not proven','Not found') then raise exception 'Result must be Better, Same, Worse, Not proven or Not found.'; end if;
        nt := case when y ? 'note' then public.clean_text(y->>'note', 2000, 'Note') else c_old.note end;
        ou := case when y ? 'our_source_url' then public.clean_url(y->>'our_source_url', 'Our source link') else c_old.our_source_url end;
        su := case when y ? 'source_url' then public.clean_url(y->>'source_url', 'Competitor source link') else c_old.source_url end;
        ot := case when y ? 'our_source_type' then public.clean_text(y->>'our_source_type', 20, 'Our source type') else c_old.our_source_type end;
        sty := case when y ? 'source_type' then public.clean_text(y->>'source_type', 20, 'Competitor source type') else c_old.source_type end;
        if ot is not null and ot not in ('Aidacare','manufacturer','retailer') then raise exception 'Source type must be Aidacare, manufacturer or retailer.'; end if;
        if sty is not null and sty not in ('Aidacare','manufacturer','retailer') then raise exception 'Source type must be Aidacare, manufacturer or retailer.'; end if;
        if nullif(y->>'id','') is not null then
          update public.why_people_buy_comparison set competitor_product = cp, our_value = ov, competitor_value = cv, result = rs, note = nt,
                 our_source_url = ou, our_source_type = ot, source_url = su, source_type = sty, date_checked = current_date
           where comparison_id = (y->>'id')::bigint
             and (competitor_product, our_value, competitor_value, result, note, our_source_url, our_source_type, source_url, source_type)
                 is distinct from (cp, ov, cv, rs, nt, ou, ot, su, sty);
          get diagnostics c = row_count; n := n + c;
        else
          insert into public.why_people_buy_comparison (reason_id, product_id, reason_no, competitor_product, our_value, competitor_value,
                 result, note, our_source_url, our_source_type, source_url, source_type, date_checked)
          values (rid, p_product_id, no, cp, ov, cv, rs, nt, ou, ot, su, sty, current_date);
          n := n + 1;
        end if;
      end loop;
    end loop;

    if n > 0 and exists (select 1 from public.why_people_buy where product_id = p_product_id) then
      insert into public.why_people_buy_progress (product_id, product, status, reason_if_skipped, date)
      values (p_product_id, prod.name, 'Done', null, current_date)
      on conflict (product_id) do update set status = 'Done', reason_if_skipped = null, date = current_date
        where why_people_buy_progress.status <> 'Done';
    end if;
  elsif p_section = 'education' then
    -- Product education (Paula, 17 Dec 2026): three short texts and a status. Only the keys sent are changed.
    if prod.discontinued then raise exception 'Discontinued products have no product education.'; end if;
    select why_we_make_it, how_we_help, what_makes_us_different, status into e_why, e_how, e_diff, e_st
      from public.product_education where product_id = p_product_id;
    e_new := not found;
    if d ? 'why_we_make_it' then e_why := public.clean_text(d->>'why_we_make_it', 500, 'Why we make it'); end if;
    if d ? 'how_we_help' then e_how := public.clean_text(d->>'how_we_help', 500, 'How we help people'); end if;
    if d ? 'what_makes_us_different' then e_diff := public.clean_text(d->>'what_makes_us_different', 500, 'What makes us different'); end if;
    if d ? 'status' then e_st := public.clean_text(d->>'status', 20, 'Status'); end if;
    e_st := coalesce(e_st, 'Proposed');
    if e_st not in ('Proposed','Confirmed') then raise exception 'Status must be Proposed or Confirmed.'; end if;
    if e_new then
      if e_why is not null or e_how is not null or e_diff is not null or e_st <> 'Proposed' then
        insert into public.product_education (product_id, why_we_make_it, how_we_help, what_makes_us_different, status, updated_at, updated_by)
        values (p_product_id, e_why, e_how, e_diff, e_st, at, who);
        n := n + 1;
      end if;
    else
      update public.product_education set why_we_make_it = e_why, how_we_help = e_how, what_makes_us_different = e_diff, status = e_st,
             updated_at = at, updated_by = who
       where product_id = p_product_id
         and (why_we_make_it, how_we_help, what_makes_us_different, status) is distinct from (e_why, e_how, e_diff, e_st);
      get diagnostics c = row_count; n := n + c;
    end if;
  else
    raise exception 'Unknown section %', p_section;
  end if;

  if n > 0 then
    insert into public.product_section_edits (product_id, section, edited_by, edited_at)
    values (p_product_id, p_section, who, at)
    on conflict (product_id, section) do update set edited_by = excluded.edited_by, edited_at = excluded.edited_at;
  end if;
  return jsonb_build_object('changed', n, 'edited_by', who, 'edited_at', at);
end $$;
revoke all on function public.save_product_info(text, text, jsonb) from public, anon;
grant execute on function public.save_product_info(text, text, jsonb) to authenticated;

-- Live updates for open pages.
do $$ begin
  execute 'alter publication supabase_realtime add table public.product_section_edits';
exception when duplicate_object then null; when undefined_object then null;
end $$;
alter function public.clean_text(text, int, text) set search_path = public;
alter function public.clean_url(text, text) set search_path = public;

-- ---------- 30 Nov 2026 (Paula) ----------
-- Open checks (the "To confirm" list: facts where sources disagree) are team only, never public.
-- Applied as migration open_checks_team_only.
drop policy if exists open_checks_read on public.open_checks;
create policy open_checks_read on public.open_checks for select to anon, authenticated
  using ((select public.is_team()));

-- Category SWOT, who we compete with: ILS and Country Care Group (incl. KCare) are fixed rows on Seat Walkers only.
-- Row 1 is always Aidacare. On every other category rows 2 to 4 are open (company and website).
-- Applied as migration swot_competitors_fixed_rows_seat_walkers_only, which also named the brand on the existing
-- draft rows 2 and 3 of Cushions, Homecare Beds, Homecare Mattresses and Wheelchairs.
create or replace function public.save_swot_competitor(p_scope text, p_item text, p_row int, p_field text, p_value text)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare st text; t timestamptz := now(); v text := nullif(trim(coalesce(p_value,'')),'');
begin
  if not public.is_team() then raise exception 'Sign in with a team email to edit a SWOT.' using errcode = '42501'; end if;
  if not public.swot_item_ok(p_scope, p_item) then raise exception 'Unknown product or category.'; end if;
  if p_row not between 1 and 4 then raise exception 'Unknown row.'; end if;
  if p_field not in ('company','website','product','reason_1','reason_2','reason_3') then raise exception 'Unknown field.'; end if;
  if p_field in ('company','website') and (p_row = 1 or (p_scope = 'category' and p_item = 'seat-walkers' and p_row <> 4)) then
    raise exception 'Only the open rows take a company and website.';
  end if;
  if v is not null and length(v) > 300 then raise exception 'Keep it under 300 characters.'; end if;
  select status into st from public.swot_entries where scope = p_scope and item_id = p_item;
  if st is null then insert into public.swot_entries (scope, item_id, status) values (p_scope, p_item, 'draft'); st := 'draft'; end if;
  if st <> 'draft' then raise exception 'This SWOT is not a draft. Move it back to draft to edit it.'; end if;
  insert into public.swot_competitors (scope, item_id, row_no, updated_at, updated_by) values (p_scope, p_item, p_row, t, public.my_name())
    on conflict (scope, item_id, row_no) do nothing;
  execute format('update public.swot_competitors set %I = $1, updated_at = $2, updated_by = $3 where scope = $4 and item_id = $5 and row_no = $6', p_field)
    using v, t, public.my_name(), p_scope, p_item, p_row;
  update public.swot_entries set updated_at = t, updated_by = public.my_name() where scope = p_scope and item_id = p_item;
  return t;
end $$;
revoke all on function public.save_swot_competitor(text, text, int, text, text) from public, anon;
grant execute on function public.save_swot_competitor(text, text, int, text, text) to authenticated;

-- ---------- Pricing by state (Paula, 30 Nov 2026) ----------
-- The weekly search looks for the top websites in NSW, VIC and QLD. A website that is not on the board yet comes in as an
-- "Add website" suggestion for that competitor product; it counts only after Paula approves it, which adds the website to
-- that competitor product. Applied as migration suggestions_add_website.
alter table public.suggestions drop constraint if exists suggestions_kind_check;
alter table public.suggestions add constraint suggestions_kind_check
  check (kind in ('Fix competitor','Fix website','Add competitor','Add website'));

create or replace function public.decide_suggestion(d jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare s suggestions; nm text := nullif(trim(d->>'name'),''); ws text := nullif(trim(d->>'website'),''); u text := nullif(trim(d->>'url'),''); nxt int;
begin
  if not public.is_admin() then raise exception 'Only Paula approves suggestions.' using errcode = '42501'; end if;
  select * into s from suggestions where suggestion_id = (d->>'id')::bigint for update;
  if not found then raise exception 'Unknown suggestion'; end if;
  if s.status <> 'Pending' then raise exception 'This suggestion was already decided.'; end if;
  if coalesce((d->>'approve')::boolean, false) then
    if s.kind = 'Fix competitor' then
      if nm is null then raise exception 'Give the competitor product name.'; end if;
      update product_competitors set competitor_name = nm where product_id = s.product_id and competitor_no = s.competitor_no;
    elsif s.kind = 'Fix website' then
      update competitor_prices set website = coalesce(ws, website), url = coalesce(u, url),
        note = concat_ws('. ', nullif(note,''), 'Website changed on review ' || to_char(current_date, 'DD Mon YYYY') || ', check the price')
      where product_id = s.product_id and competitor_no = s.competitor_no and site_no = s.site_no;
    elsif s.kind = 'Add website' then
      if s.competitor_no is null then raise exception 'This suggestion has no competitor product.'; end if;
      if coalesce(ws, s.suggested_website) is null then raise exception 'Give the website name.'; end if;
      select coalesce(max(site_no), 0) + 1 into nxt from competitor_prices where product_id = s.product_id and competitor_no = s.competitor_no;
      insert into competitor_prices(product_id, competitor_no, site_no, website, url, note)
      values (s.product_id, s.competitor_no, nxt, coalesce(ws, s.suggested_website), coalesce(u, s.suggested_url), 'Added from the state price search, price to check');
    else
      if nm is null then raise exception 'Give the competitor product name.'; end if;
      select coalesce(max(competitor_no), 0) + 1 into nxt from product_competitors where product_id = s.product_id;
      insert into product_competitors(product_id, competitor_no, competitor_name) values (s.product_id, nxt, nm);
      if ws is not null or u is not null then
        insert into competitor_prices(product_id, competitor_no, site_no, website, url, note)
        values (s.product_id, nxt, 1, coalesce(ws, ''), u, 'Added on review, price to check');
      end if;
    end if;
  end if;
  update suggestions set status = case when coalesce((d->>'approve')::boolean, false) then 'Approved' else 'Rejected' end,
    decided_by = public.my_email(), decided_at = now(), decision_note = nullif(trim(d->>'note'),'')
  where suggestion_id = s.suggestion_id;
end $$;
revoke all on function public.decide_suggestion(jsonb) from public, anon;
grant execute on function public.decide_suggestion(jsonb) to authenticated;

-- ---------- Product education (Paula, 17 Dec 2026) ----------
-- A short explanation of each product that Sales and Customer Service can read in one minute and repeat to a customer:
-- why we make it, how we help people, what makes us different. One row per product. Applied as migration product_education.
-- Read: the team always; visitors only a Confirmed row while the "education" section is switched on (starts off).
-- Writes only through save_product_info with p_section 'education' (Paula or the category manager who owns the product).
create table if not exists public.product_education (
  product_id               text primary key references public.products on delete cascade,
  why_we_make_it           text,
  how_we_help              text,
  what_makes_us_different  text,
  status                   text not null default 'Proposed' check (status in ('Proposed','Confirmed')),
  updated_at               timestamptz not null default now(),
  updated_by               text
);
alter table public.product_education enable row level security;
revoke all on public.product_education from anon, authenticated;
drop policy if exists product_education_read on public.product_education;
create policy product_education_read on public.product_education for select to anon, authenticated
  using ((select public.is_team()) or (status = 'Confirmed' and (select public.section_visible('education'))));
grant select on public.product_education to anon, authenticated;
drop trigger if exists product_education_history on public.product_education;
create trigger product_education_history after insert or update or delete on public.product_education
  for each row execute function public.log_change();

insert into public.sections (section_id, name, description, table_names, sort_order, visible_to_sales, updated_at, updated_by)
select 'education', 'Product education', 'Why we make it, how we help people and what makes us different, for each product. Only Confirmed texts show.',
       'product_education', coalesce(max(sort_order), 0) + 1, false, now(), 'setup'
  from public.sections
on conflict (section_id) do nothing;

-- "Last edited by" now also covers Product education. Visitors see it only while that section is on.
do $$ declare c text; begin
  for c in select conname from pg_constraint where conrelid = 'public.product_section_edits'::regclass and contype = 'c' loop
    execute format('alter table public.product_section_edits drop constraint %I', c);
  end loop;
end $$;
alter table public.product_section_edits add constraint product_section_edits_section_check
  check (section in ('overview','why_buy','education'));
drop policy if exists product_section_edits_read on public.product_section_edits;
create policy product_section_edits_read on public.product_section_edits for select to anon, authenticated
  using (section = 'overview' or (select public.is_team())
         or (section = 'why_buy' and (select public.section_visible('why_buy')))
         or (section = 'education' and (select public.section_visible('education'))));

do $$ begin
  execute 'alter publication supabase_realtime add table public.product_education';
exception when duplicate_object then null; when undefined_object then null;
end $$;
-- save_product_info (above) takes p_section 'education'; the migration also replaced that function.
