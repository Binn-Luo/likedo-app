set role authenticated;
do $$
declare
 v_owner uuid := '00000000-0000-0000-0000-000000000001';
 v_other uuid := '00000000-0000-0000-0000-000000000002';
 v_product uuid := '10000000-0000-0000-0000-000000000001';
 v_other_product uuid := '10000000-0000-0000-0000-000000000002';
 v_id uuid;
 v_url text := 'https://project.supabase.co/storage/v1/object/public/product-media/00000000-0000-0000-0000-000000000001/10000000-0000-0000-0000-000000000001/photo.webp';
 v_count integer;
begin
 perform set_config('request.jwt.claim.sub',v_owner::text,false);
 if has_table_privilege('authenticated','public.seller_product_media_uploads','UPDATE') then
   raise exception 'client must not self-certify product media upload';
 end if;
 begin
   insert into public.seller_product_media_uploads(owner_id,product_id,object_path)
   values(v_owner,v_other_product,v_owner::text||'/'||v_other_product::text||'/foreign.webp');
   raise exception 'seller must not stage media against another seller product';
 exception when others then
   if sqlerrm='seller must not stage media against another seller product' then raise; end if;
   if sqlerrm not like '%row-level security%' then raise; end if;
 end;
 insert into public.seller_product_media_uploads(owner_id,product_id,object_path)
 values(v_owner,v_product,v_owner::text||'/'||v_product::text||'/photo.webp') returning id into v_id;
 begin
   perform public.attach_seller_product_media_uploads(v_product,array[v_url],v_url);
   raise exception 'pending upload must not attach';
 exception when others then
   if sqlerrm='pending upload must not attach' then raise; end if;
   if sqlerrm not like '%still pending%' then raise; end if;
 end;
 perform public.test_put_product_media_object(v_owner::text||'/'||v_product::text||'/photo.webp');
 perform public.mark_seller_product_media_uploaded(v_id);
 perform public.test_delete_product_media_object(v_owner::text||'/'||v_product::text||'/photo.webp');
 begin
   perform public.attach_seller_product_media_uploads(v_product,array[v_url],v_url);
   raise exception 'missing Storage object must not attach';
 exception when others then
   if sqlerrm='missing Storage object must not attach' then raise; end if;
   if sqlerrm not like '%Storage object is missing%' then raise; end if;
 end;
 perform public.test_put_product_media_object(v_owner::text||'/'||v_product::text||'/photo.webp');
 begin
   perform public.attach_seller_product_media_uploads(v_other_product,array[v_url],v_url);
   raise exception 'another seller must not attach product media';
 exception when others then
   if sqlerrm='another seller must not attach product media' then raise; end if;
   if sqlerrm not like '%not owned%' then raise; end if;
 end;
 begin
   perform public.attach_seller_product_media_uploads(v_product,array['https://wrong.example/photo.webp'],null);
   raise exception 'unreferenced staged media must not attach';
 exception when others then
   if sqlerrm='unreferenced staged media must not attach' then raise; end if;
   if sqlerrm not like '%must be referenced%' then raise; end if;
 end;
 perform public.attach_seller_product_media_uploads(v_product,array[v_url],v_url);
 select count(*) into v_count from public.seller_product_media_uploads where id=v_id;
 if v_count<>0 then raise exception 'successful attach must remove receipt'; end if;
 if not exists(select 1 from public.products where id=v_product and image_urls=array[v_url] and cover_image_url=v_url) then
   raise exception 'image URLs were not atomically attached';
 end if;
 insert into public.seller_product_media_uploads(owner_id,product_id,object_path)
 values(v_owner,v_product,v_owner::text||'/'||v_product::text||'/orphan.webp') returning id into v_id;
 perform set_config('request.jwt.claim.sub',v_other::text,false);
 select count(*) into v_count from public.seller_product_media_uploads where id=v_id;
 if v_count<>0 then raise exception 'other seller must not read upload receipt'; end if;
 begin
   perform public.mark_seller_product_media_uploaded(v_id);
   raise exception 'other seller must not mark receipt uploaded';
 exception when others then
   if sqlerrm='other seller must not mark receipt uploaded' then raise; end if;
   if sqlerrm not like '%not found%' then raise; end if;
 end;
end $$;
reset role;
