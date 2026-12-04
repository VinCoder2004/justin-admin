-- BULK DATA: +26 products (with sizes), +40 customers, ~600 orders over 12 months.
-- Run ONCE in the SQL Editor, after 002_storefront.sql. (Running twice fails on duplicate order numbers - that's the safety net.)
-- NOTE: image URLs reuse the 9 original photos by category. Upload real photos per product from the admin Products page.

create temp table new_ids (id bigint);

with ins as (
  insert into products (name, category, description, price, stock, status, image, color, tag, old_price, updated_at)
  select n, c, d, pr, 40, 'Active',
    case c when 'Tops' then (array['https://images.unsplash.com/photo-1521572163474-6864f9cf17ab?w=600&q=85','https://images.unsplash.com/photo-1598033129183-c4f50c736f10?w=600&q=85','https://images.unsplash.com/photo-1503341504253-dff4815485f1?w=600&q=85','https://images.unsplash.com/photo-1625910513413-5fc45e33ef72?w=600&q=85'])[1 + rn % 4]
           when 'Bottoms' then (array['https://images.unsplash.com/photo-1542272604-787c3835535d?w=600&q=85','https://images.unsplash.com/photo-1473966968600-fa801b869a1a?w=600&q=85','https://images.unsplash.com/photo-1591195853828-11db59a44f6b?w=600&q=85'])[1 + rn % 3]
           else (array['https://images.unsplash.com/photo-1543076447-215ad9ba6923?w=600&q=85','https://images.unsplash.com/photo-1556821840-3a63f95609a7?w=600&q=85'])[1 + rn % 2] end,
    col, tg, old, now() - (rn || ' hours')::interval
  from (select row_number() over () as rn, * from (values
    ('Ribbed Tank Top','Tops','A stretchy ribbed tank that layers under anything.',399,'Cream',null,null::numeric),
    ('Boxy Graphic Tee','Tops','A boxy cotton tee with a soft-print graphic on the chest.',599,'Off-white','New',null),
    ('Long Sleeve Henley','Tops','A button-placket henley in breathable waffle knit.',849,'Oat',null,null),
    ('Striped Breton Shirt','Tops','Classic navy stripes on soft cotton jersey.',749,'Navy stripe',null,null),
    ('Oxford Button-Down','Tops','A crisp cotton oxford with a relaxed collar.',999,'Sky blue','Bestseller',1199),
    ('Cropped Knit Top','Tops','A lightweight knit top with a cropped, easy shape.',649,'Dusty rose','New',null),
    ('Mock-Neck Tee','Tops','A fitted mock-neck in smooth stretch cotton.',549,'Black',null,null),
    ('Camp Collar Shirt','Tops','A short-sleeve camp shirt with a breezy open collar.',899,'Sage','New',null),
    ('Pocket Tee','Tops','A midweight tee with a simple chest pocket.',449,'Heather gray',null,null),
    ('V-Neck Basic Tee','Tops','A soft everyday v-neck that goes with everything.',429,'White','Bestseller',null),
    ('Wide-Leg Trousers','Bottoms','Flowing wide-leg trousers with a high, comfy waist.',1199,'Charcoal','New',null),
    ('Cargo Pants','Bottoms','Utility pants with roomy side pockets and a tapered leg.',1399,'Khaki',null,1599),
    ('Pleated Midi Skirt','Bottoms','A swishy pleated skirt that falls below the knee.',1099,'Camel',null,null),
    ('Denim Shorts','Bottoms','Washed denim shorts with a clean, rolled hem.',849,'Light wash',null,null),
    ('Jogger Sweatpants','Bottoms','Brushed-fleece joggers with a drawstring waist.',899,'Heather gray','Bestseller',null),
    ('Black Skinny Jeans','Bottoms','Stretch denim in a close-fitting, all-day cut.',1249,'Black',null,null),
    ('Linen Drawstring Pants','Bottoms','Airy linen pants with an easy drawstring waist.',1099,'Natural','New',null),
    ('Bermuda Shorts','Bottoms','Knee-length cotton shorts with a tailored finish.',949,'Stone',null,null),
    ('Bomber Jacket','Outerwear','A smooth satin-finish bomber with ribbed trims.',1999,'Olive','Limited',2399),
    ('Cropped Cardigan','Outerwear','A soft button-up cardigan in a cropped length.',1299,'Ivory',null,null),
    ('Zip-Up Windbreaker','Outerwear','A packable windbreaker that shrugs off light rain.',1599,'Navy',null,null),
    ('Quilted Vest','Outerwear','A lightweight quilted vest for easy layering.',1399,'Black','New',null),
    ('Trench Coat','Outerwear','A timeless belted trench in water-resistant twill.',2899,'Tan','Limited',null),
    ('Fleece Pullover','Outerwear','A cozy half-zip fleece with a stand-up collar.',1349,'Rust',null,null),
    ('Varsity Jacket','Outerwear','A heritage varsity jacket with contrast sleeves.',2499,'Forest',null,null),
    ('Corduroy Overshirt','Outerwear','A heavy corduroy overshirt worn open or buttoned.',1699,'Brown','New',null)
  ) t(n, c, d, pr, col, tg, old)) q
  returning id
) insert into new_ids select id from ins;

-- Sizes were auto-created by trigger; make stock realistic (some sold out, some low, most healthy)
update product_variants v set stock = case
  when random() < .10 then 0
  when random() < .25 then 1 + floor(random() * 5)::int
  else 8 + floor(random() * 40)::int end
where v.product_id in (select id from new_ids);
update products set status = 'Inactive' where name in ('Varsity Jacket', 'Bermuda Shorts');

-- Customers
insert into customers (name, email, phone, status, joined_at)
select n, lower(replace(n, ' ', '.')) || '@email.com',
  '+63 9' || (10 + floor(random() * 80))::int || ' ' || lpad(floor(random() * 1000)::int::text, 3, '0') || ' ' || lpad(floor(random() * 10000)::int::text, 4, '0'),
  case when random() < .9 then 'Active' else 'Inactive' end, current_date - floor(random() * 400)::int
from unnest(array['Andrea Villanueva','Marco Dela Cruz','Katrina Mendoza','Rafael Aquino','Bianca Flores','Lorenzo Castillo','Patricia Navarro','Gabriel Ocampo','Nicole Domingo','Javier Soriano','Trisha Pascual','Emilio Bernardo','Carla Dizon','Mateo Rivera','Hannah Salazar','Dominic Valdez','Angela Padilla','Santiago Mercado','Kristine Aguilar','Adrian Manalo','Jasmine Cortez','Vincent Roxas','Mikaela Torres','Diego Fernandez','Samantha Gonzales','Ethan Magsaysay','Leah Santiago','Francis Abad','Maricel Rosales','Joshua Tolentino','Corinne Alvarez','Nathan Evangelista','Bea Marquez','Luis Hernandez','Denise Policarpio','Kenji Yamada','Tessa Lopez','Ramon Cabrera','Isla Gutierrez','Oliver Sy']) as n
on conflict (email) do nothing;

-- Orders: 600 historical, skewed toward recent months; ~70 in the last 36 hours so "today" looks busy.
-- Inserted directly (no stock deduction) so the stock levels above stay intact.
do $$
declare i int; oid bigint; c record; pr record; ts timestamptz; st text; m text; pay text; r float; q int; tot numeric; fee numeric;
begin
  for i in 1..600 loop
    ts := case when i <= 30 then now() - random() * interval '14 hours'
               when i <= 70 then now() - interval '1 day' - random() * interval '14 hours'
               else now() - power(random(), 1.4) * interval '365 days' end;
    r := random();
    m := case when r < .35 then 'Cash on Delivery' when r < .70 then 'GCash' when r < .85 then 'Maya' else 'Card' end;
    st := case when ts < now() - interval '2 days' then (case when random() < .07 then 'Cancelled' else 'Completed' end)
               else (array['Completed','Packing','Pending'])[1 + floor(random() * 3)::int] end;
    if st = 'Pending' and m = 'Cash on Delivery' then st := 'Packing'; end if;
    pay := case st when 'Completed' then 'Paid' when 'Packing' then (case when m = 'Cash on Delivery' then 'Pending' else 'Paid' end) else 'Pending' end;
    select * into c from customers where status = 'Active' order by random() limit 1;
    insert into orders (order_no, customer_id, payment, method, status, created_at, ship_name, ship_phone, ship_address, restocked)
    values ('DM-' || lpad((320 + i)::text, 4, '0'), c.id, pay, m, st, ts, c.name, c.phone,
            (floor(random() * 300) + 1)::int || ' ' || (array['Rizal St','Mabini Ave','Luna St','Bonifacio Rd','Del Pilar St'])[1 + floor(random() * 5)::int] || ', '
            || (array['Quezon City','Makati','Cebu City','Davao City','Iloilo City','Bacolod City','Pasig','Baguio'])[1 + floor(random() * 8)::int], false)
    returning id into oid;
    tot := 0;
    for pr in select v.id as vid, v.size, p.id as pid, p.name, p.price from product_variants v join products p on p.id = v.product_id
              where p.status = 'Active' order by random() limit 1 + floor(random() * 3)::int loop
      q := 1 + floor(random() * 3)::int;
      insert into order_items (order_id, product_id, variant_id, product_name, size, quantity, price) values (oid, pr.pid, pr.vid, pr.name, pr.size, q, pr.price);
      tot := tot + pr.price * q;
    end loop;
    fee := case when tot >= 2500 then 0 else 150 end;
    update orders set shipping_fee = fee where id = oid;
    insert into payments (order_id, method, amount, status, created_at)
    values (oid, m, tot + fee, case when st = 'Cancelled' then 'Cancelled' when pay = 'Paid' then 'Approved' else 'Pending' end, ts);
  end loop;
end $$;

-- Check
select (select count(*) from products) as products, (select count(*) from product_variants) as sizes,
       (select count(*) from customers) as customers, (select count(*) from orders) as orders,
       (select count(*) from orders where created_at > now() - interval '24 hours') as last_24h;
