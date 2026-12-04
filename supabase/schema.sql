-- Daily Moods Clothing Admin — schema, RLS, storage, realtime
create table products (
  id bigint generated always as identity primary key,
  name text not null,
  category text not null check (category in ('Tops','Bottoms','Outerwear')),
  description text not null default '',
  price numeric(10,2) not null check (price > 0),
  stock int not null default 0 check (stock >= 0),
  status text not null default 'Active' check (status in ('Active','Inactive')),
  image text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table customers (
  id bigint generated always as identity primary key,
  name text not null,
  email text not null unique,
  phone text,
  status text not null default 'Active' check (status in ('Active','Inactive')),
  joined_at date not null default current_date
);
create sequence order_seq start 1049;
create table orders (
  id bigint generated always as identity primary key,
  order_no text not null unique default ('DM-' || nextval('order_seq')),
  customer_id bigint references customers(id) on delete set null,
  payment text not null default 'Pending' check (payment in ('Paid','Pending')),
  method text not null default 'Cash',
  status text not null default 'Pending' check (status in ('Completed','Packing','Pending','Cancelled')),
  created_at timestamptz not null default now()
);
create table order_items (
  id bigint generated always as identity primary key,
  order_id bigint not null references orders(id) on delete cascade,
  product_id bigint references products(id) on delete set null,
  product_name text not null,
  quantity int not null check (quantity > 0),
  price numeric(10,2) not null
);
create index on orders (created_at desc);
create index on order_items (order_id);

create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default 'Administrator',
  email text,
  phone text default '',
  prefs jsonb not null default '{"orders":true,"stock":true,"reports":false}'
);
create function handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into profiles(id, full_name, email)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name','Administrator'), new.email);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

-- RLS: single-tenant admin portal. Only signed-in users touch data. DISABLE public sign-ups in Auth settings.
alter table products enable row level security;
alter table customers enable row level security;
alter table orders enable row level security;
alter table order_items enable row level security;
alter table profiles enable row level security;
create policy "admin all" on products for all to authenticated using (true) with check (true);
create policy "admin all" on customers for all to authenticated using (true) with check (true);
create policy "admin all" on orders for all to authenticated using (true) with check (true);
create policy "admin all" on order_items for all to authenticated using (true) with check (true);
create policy "own profile" on profiles for all to authenticated using (auth.uid() = id) with check (auth.uid() = id);

-- Product image storage
insert into storage.buckets (id, name, public) values ('product-images','product-images', true) on conflict do nothing;
create policy "public read images" on storage.objects for select using (bucket_id = 'product-images');
create policy "admin write images" on storage.objects for all to authenticated
  using (bucket_id = 'product-images') with check (bucket_id = 'product-images');

-- Live updates
alter publication supabase_realtime add table products, orders, order_items, customers;
