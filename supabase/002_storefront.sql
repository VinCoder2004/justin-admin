-- Run once in SQL Editor (after schema.sql + seed.sql). Adds roles, sizes, payments, checkout & restock logic.

-- ROLES: existing users become admins; new sign-ups are customers
alter table profiles add column role text not null default 'customer' check (role in ('admin','customer'));
update profiles set role = 'admin';
create function is_admin() returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from profiles where id = auth.uid() and role = 'admin') $$;
revoke update on profiles from authenticated;
grant update (full_name, email, phone, prefs) on profiles to authenticated;  -- users can't promote themselves

-- NEW COLUMNS
alter table products add column color text, add column tag text, add column old_price numeric(10,2);
update products p set color = v.c, tag = v.t, old_price = v.o from (values
 ('Essential Cotton Tee','Soft white','Bestseller',null::numeric),('Relaxed Linen Shirt','Warm sand','New',1099),
 ('Straight-Leg Jeans','Deep indigo',null,null),('Denim Jacket','Vintage blue','Limited',null),
 ('Everyday Polo','Forest',null,null),('Essential Hoodie','Rust',null,null),
 ('Classic Chinos','Olive',null,null),('Oversized Black Tee','Washed black',null,null)) v(n,c,t,o) where p.name = v.n;
alter table customers add column auth_user_id uuid unique references auth.users(id) on delete set null;
alter table orders add column ship_name text, add column ship_phone text, add column ship_address text,
  add column shipping_fee numeric(10,2) not null default 0, add column restocked boolean not null default false, add column expires_at timestamptz;

-- SIZES (stock per size; products.stock stays = sum so the admin keeps working)
create table product_variants (
  id bigint generated always as identity primary key,
  product_id bigint not null references products(id) on delete cascade,
  size text not null, stock int not null default 0 check (stock >= 0), unique (product_id, size));
alter table order_items add column size text, add column variant_id bigint references product_variants(id) on delete set null;
create function make_variants(pid bigint) returns void language sql as $$
  insert into product_variants (product_id, size, stock)
  select p.id, s.size, p.stock / 4 + case when s.n = 1 then p.stock % 4 else 0 end
  from products p cross join lateral unnest(case when p.category = 'Bottoms' then array['28','30','32','34'] else array['S','M','L','XL'] end)
  with ordinality s(size, n) where p.id = pid $$;
select make_variants(id) from products;
create function sync_stock() returns trigger language plpgsql as $$
declare pid bigint := coalesce(new.product_id, old.product_id);
begin update products set stock = (select coalesce(sum(stock),0) from product_variants where product_id = pid), updated_at = now() where id = pid; return null; end $$;
create trigger variants_sync after insert or update or delete on product_variants for each row execute function sync_stock();
create function new_product_sizes() returns trigger language plpgsql as $$ begin perform make_variants(new.id); return null; end $$;
create trigger product_sizes after insert on products for each row execute function new_product_sizes();

create table payments (
  id bigint generated always as identity primary key,
  order_id bigint not null references orders(id) on delete cascade,
  method text not null, amount numeric(10,2) not null,
  status text not null default 'Pending' check (status in ('Pending','Approved','Declined','Cancelled')),
  created_at timestamptz not null default now());

-- RLS: admins everything; customers read active products and ONLY their own orders
alter table product_variants enable row level security; alter table payments enable row level security;
drop policy "admin all" on products; drop policy "admin all" on customers; drop policy "admin all" on orders; drop policy "admin all" on order_items;
create policy admin_all on products for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all on customers for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all on orders for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all on order_items for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all on product_variants for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all on payments for all to authenticated using (is_admin()) with check (is_admin());
create policy shop_read on products for select to anon, authenticated using (status = 'Active');
create policy shop_read on product_variants for select to anon, authenticated using (true);
create policy own_row on customers for select to authenticated using (auth_user_id = auth.uid());
create policy own_orders on orders for select to authenticated using (customer_id in (select id from customers where auth_user_id = auth.uid()));
create policy own_items on order_items for select to authenticated using (order_id in (select o.id from orders o join customers c on c.id = o.customer_id where c.auth_user_id = auth.uid()));
create policy own_pay on payments for select to authenticated using (order_id in (select o.id from orders o join customers c on c.id = o.customer_id where c.auth_user_id = auth.uid()));
grant select on products, product_variants to anon;
grant select, insert, update, delete on product_variants, payments to authenticated;
grant usage, select on all sequences in schema public to authenticated;

-- RESTOCK: any move to Cancelled returns stock exactly once; completed orders can't be cancelled
create function order_cancel_guard() returns trigger language plpgsql as $$
begin
  if new.status = 'Cancelled' and old.status <> 'Cancelled' then
    if old.status = 'Completed' then raise exception 'Completed orders cannot be cancelled'; end if;
    if not old.restocked then
      update product_variants v set stock = v.stock + i.quantity from order_items i where i.order_id = new.id and i.variant_id = v.id;
      new.restocked := true;
    end if;
    update payments set status = 'Cancelled' where order_id = new.id and status = 'Pending';
  end if;
  return new;
end $$;
create trigger orders_cancel before update of status on orders for each row execute function order_cancel_guard();

-- CHECKOUT: prices & stock are checked/deducted inside the database, never trusted from the browser
create function place_order(p_items jsonb, p_method text, p_name text, p_phone text, p_address text) returns text
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); cid bigint; oid bigint; it jsonb; v record; sub numeric := 0; fee numeric; online boolean; no text;
begin
  if uid is null then raise exception 'Please sign in to check out'; end if;
  if p_method not in ('GCash','Maya','Card','Cash on Delivery') then raise exception 'Invalid payment method'; end if;
  if jsonb_array_length(p_items) = 0 then raise exception 'Your bag is empty'; end if;
  online := p_method <> 'Cash on Delivery';
  for it in select * from jsonb_array_elements(p_items) loop
    select v2.id, v2.stock, p.price, p.name, p.status into v from product_variants v2 join products p on p.id = v2.product_id
      where v2.id = (it->>'variant_id')::bigint for update of v2;
    if not found or v.status <> 'Active' then raise exception 'An item is no longer available'; end if;
    if (it->>'qty')::int < 1 or v.stock < (it->>'qty')::int then raise exception 'Not enough stock for %', v.name; end if;
    sub := sub + v.price * (it->>'qty')::int;
  end loop;
  fee := case when sub >= 2500 then 0 else 150 end;
  insert into customers (name, email, phone, auth_user_id) values (p_name, (select email from auth.users where id = uid), p_phone, uid)
    on conflict (email) do update set auth_user_id = uid, phone = excluded.phone returning id into cid;
  insert into orders (customer_id, payment, method, status, ship_name, ship_phone, ship_address, shipping_fee, expires_at)
    values (cid, 'Pending', p_method, case when online then 'Pending' else 'Packing' end, p_name, p_phone, p_address, fee,
            case when online then now() + interval '15 minutes' end) returning id, order_no into oid, no;
  for it in select * from jsonb_array_elements(p_items) loop
    insert into order_items (order_id, product_id, variant_id, product_name, size, quantity, price)
      select oid, p.id, v2.id, p.name, v2.size, (it->>'qty')::int, p.price from product_variants v2 join products p on p.id = v2.product_id where v2.id = (it->>'variant_id')::bigint;
    update product_variants set stock = stock - (it->>'qty')::int where id = (it->>'variant_id')::bigint;
  end loop;
  insert into payments (order_id, method, amount) values (oid, p_method, sub + fee);
  return no;
end $$;

-- MOCK GATEWAY: approve marks Paid -> Packing; decline keeps the order open for retry until it expires
create function pay_order(p_order_no text, p_approve boolean) returns void language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where order_no = p_order_no and customer_id in (select id from customers where auth_user_id = auth.uid()) for update;
  if not found then raise exception 'Order not found'; end if;
  if o.status <> 'Pending' or o.payment = 'Paid' then raise exception 'This order is not awaiting payment'; end if;
  if p_approve then
    update orders set payment = 'Paid', status = 'Packing', expires_at = null where id = o.id;
    update payments set status = 'Approved' where order_id = o.id;
  else update payments set status = 'Declined' where order_id = o.id; end if;
end $$;

create function cancel_order(p_order_no text) returns void language plpgsql security definer set search_path = public as $$
begin
  update orders set status = 'Cancelled' where order_no = p_order_no and payment <> 'Paid' and status in ('Pending','Packing')
    and customer_id in (select id from customers where auth_user_id = auth.uid());
  if not found then raise exception 'This order can no longer be cancelled'; end if;
end $$;

-- EXPIRY: unpaid online orders auto-cancel after 15 min (stock returns). The store calls this on load;
-- for exact timing also enable pg_cron:  select cron.schedule('expire-orders','* * * * *','select expire_orders()');
create function expire_orders() returns void language sql security definer set search_path = public as
$$ update orders set status = 'Cancelled' where status = 'Pending' and payment = 'Pending' and expires_at < now() $$;
grant execute on function place_order, pay_order, cancel_order to authenticated;
grant execute on function expire_orders to anon, authenticated;
alter publication supabase_realtime add table payments, product_variants;
