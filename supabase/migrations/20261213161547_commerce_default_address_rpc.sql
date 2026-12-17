create or replace function public.set_default_customer_address(target_address_id uuid)
returns void
language plpgsql
security invoker
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.customer_addresses
    where id = target_address_id and user_id = (select auth.uid())
  ) then
    raise exception 'Address not found' using errcode = 'P0002';
  end if;
  update public.customer_addresses
    set is_default = false, updated_at = now()
    where user_id = (select auth.uid()) and is_default = true;
  update public.customer_addresses
    set is_default = true, updated_at = now()
    where id = target_address_id and user_id = (select auth.uid());
end;
$$;
revoke all on function public.set_default_customer_address(uuid) from public, anon;
grant execute on function public.set_default_customer_address(uuid) to authenticated;