-- Run AFTER schema.sql. Seeds the Figma data + ~320 historical orders so charts/reports are live.
insert into products (name, category, description, price, stock, image, updated_at) values
('Essential Cotton Tee','Tops','A soft, breathable cotton crewneck made for everyday wear.',499,86,'https://images.unsplash.com/photo-1521572163474-6864f9cf17ab?w=600&q=85',now()-interval '1 hour'),
('Relaxed Linen Shirt','Tops','An airy linen button-down with an easy, relaxed fit.',899,48,'https://images.unsplash.com/photo-1598033129183-c4f50c736f10?w=600&q=85',now()-interval '90 minutes'),
('Oversized Black Tee','Tops','A heavyweight cotton tee with dropped shoulders and a relaxed silhouette.',699,12,'https://images.unsplash.com/photo-1503341504253-dff4815485f1?w=600&q=85',now()-interval '2 hours'),
('Everyday Polo','Tops','A versatile cotton piqué polo with a clean, classic collar.',699,32,'https://images.unsplash.com/photo-1625910513413-5fc45e33ef72?w=600&q=85',now()-interval '1 day'),
('Straight-Leg Jeans','Bottoms','Timeless indigo denim with a comfortable straight-leg cut.',1299,64,'https://images.unsplash.com/photo-1542272604-787c3835535d?w=600&q=85',now()-interval '30 minutes'),
('Classic Chinos','Bottoms','Tailored cotton-twill chinos for workdays and weekends.',999,9,'https://images.unsplash.com/photo-1473966968600-fa801b869a1a?w=600&q=85',now()-interval '3 hours'),
('Everyday Shorts','Bottoms','Lightweight cotton shorts with practical pockets and an easy fit.',999,27,'https://images.unsplash.com/photo-1591195853828-11db59a44f6b?w=600&q=85',now()-interval '1 day'),
('Denim Jacket','Outerwear','A classic denim layer with metal buttons and roomy front pockets.',1799,7,'https://images.unsplash.com/photo-1543076447-215ad9ba6923?w=600&q=85',now()-interval '2 hours'),
('Essential Hoodie','Outerwear','A cozy fleece hoodie with a kangaroo pocket and ribbed cuffs.',1499,23,'https://images.unsplash.com/photo-1556821840-3a63f95609a7?w=600&q=85',now()-interval '1 day');

insert into customers (name,email,phone,status,joined_at) values
('Sofia Reyes','sofia.reyes@email.com','+63 917 456 8201','Active','2026-08-12'),
('Miguel Santos','miguel.s@email.com','+63 918 332 7654','Active','2026-07-28'),
('Isabella Cruz','isabella.c@email.com','+63 905 821 0045','Active','2026-09-04'),
('Daniel Lim','daniel.lim@email.com','+63 917 112 9084','Active','2026-06-19'),
('Alyssa Tan','alyssa.tan@email.com','+63 939 657 1224','Active','2026-08-02'),
('Paolo Garcia','paolo.g@email.com','+63 917 443 2091','Inactive','2026-05-16'),
('Camille Ramos','camille.r@email.com','+63 920 118 4432','Active','2026-04-21'),
('Joaquin Bautista','joaquin.b@email.com','+63 927 604 3310','Active','2026-03-09');

-- The six orders shown in the Figma design
insert into orders (order_no,customer_id,payment,method,status,created_at)
select v.no,(select id from customers where name=v.c),v.pay,v.m,v.s,now()-v.ago from (values
 ('DM-1048','Sofia Reyes','Paid','GCash','Completed',interval '10 minutes'),
 ('DM-1047','Miguel Santos','Paid','Cash','Packing',interval '25 minutes'),
 ('DM-1046','Isabella Cruz','Pending','Cash','Pending',interval '40 minutes'),
 ('DM-1045','Daniel Lim','Paid','Card','Completed',interval '1 hour'),
 ('DM-1044','Alyssa Tan','Paid','GCash','Completed',interval '1 day 2 hours'),
 ('DM-1043','Paolo Garcia','Paid','Cash','Cancelled',interval '1 day 3 hours')
) v(no,c,pay,m,s,ago);
insert into order_items (order_id,product_id,product_name,quantity,price)
select (select id from orders where order_no=v.no),p.id,p.name,v.q,p.price from (values
 ('DM-1048','Oversized Black Tee',2),('DM-1048','Classic Chinos',1),('DM-1047','Denim Jacket',2),
 ('DM-1046','Essential Cotton Tee',1),('DM-1046','Straight-Leg Jeans',1),('DM-1045','Relaxed Linen Shirt',3),
 ('DM-1044','Essential Hoodie',1),('DM-1044','Everyday Shorts',1),('DM-1043','Everyday Polo',2)
) v(no,pn,q) join products p on p.name=v.pn;

-- Historical orders (last 12 months) for charts & reports
do $$
declare i int; oid bigint; cid bigint; ts timestamptz; st text; pr record;
begin
  for i in 1..320 loop
    ts := case when i<=14 then now()-random()*interval '14 hours'
               when i<=26 then now()-interval '1 day'-random()*interval '12 hours'
               else now()-random()*interval '360 days' end;
    st := case when ts < now()-interval '2 days' then (case when random()<.06 then 'Cancelled' else 'Completed' end)
               else (array['Completed','Packing','Pending'])[1+floor(random()*3)::int] end;
    select id into cid from customers order by random() limit 1;
    insert into orders(order_no,customer_id,payment,method,status,created_at)
    values('DM-'||lpad(i::text,4,'0'),cid,case when st='Pending' then 'Pending' else 'Paid' end,
           (array['Cash','GCash','Card'])[1+floor(random()*3)::int],st,ts) returning id into oid;
    for pr in select id,name,price from products order by random() limit 1+floor(random()*3)::int loop
      insert into order_items(order_id,product_id,product_name,quantity,price)
      values(oid,pr.id,pr.name,1+floor(random()*3)::int,pr.price);
    end loop;
  end loop;
end $$;
