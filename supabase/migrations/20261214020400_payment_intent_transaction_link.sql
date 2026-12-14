-- Link a provider payment transaction to its originating payment intent.
-- The transaction ledger remains authoritative for provider verification and refunds.

alter table public.payment_intents
  add column if not exists payment_transaction_id uuid;

create unique index if not exists payment_intents_payment_transaction_uidx
  on public.payment_intents(payment_transaction_id)
  where payment_transaction_id is not null;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'payment_intents_payment_transaction_id_fkey'
      and conrelid = 'public.payment_intents'::regclass
  ) then
    alter table public.payment_intents
      add constraint payment_intents_payment_transaction_id_fkey
      foreign key (payment_transaction_id)
      references public.payment_transactions(id)
      on delete restrict;
  end if;
end
$$;

alter table public.payment_intents
  drop constraint if exists payment_intents_status_check;

alter table public.payment_intents
  add constraint payment_intents_status_check
  check (status in (
    'created','requires_action','processing','succeeded',
    'failed','cancelled','expired','partially_refunded','refunded'
  ));

create or replace function public.sync_payment_intent_from_transaction()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.payment_intents
  set status = case new.payment_status
        when 'created' then 'created'
        when 'requires_action' then 'requires_action'
        when 'processing' then 'processing'
        when 'succeeded' then 'succeeded'
        when 'failed' then 'failed'
        when 'cancelled' then 'cancelled'
        when 'partially_refunded' then 'partially_refunded'
        when 'refunded' then 'refunded'
        else status
      end,
      updated_at = now()
  where payment_transaction_id = new.id;

  return new;
end;
$$;

revoke all on function public.sync_payment_intent_from_transaction()
  from public, anon, authenticated;

drop trigger if exists payment_transactions_sync_payment_intent
  on public.payment_transactions;

create trigger payment_transactions_sync_payment_intent
after update of payment_status on public.payment_transactions
for each row
when (old.payment_status is distinct from new.payment_status)
execute function public.sync_payment_intent_from_transaction();

create or replace function public.link_payment_transaction_to_intent(
  p_payment_intent_id uuid,
  p_payment_transaction_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_intent public.payment_intents%rowtype;
  v_payment public.payment_transactions%rowtype;
  v_status text;
begin
  if p_payment_intent_id is null or p_payment_transaction_id is null then
    raise exception 'PAYMENT_INTENT_TRANSACTION_LINK_INVALID'
      using errcode = '22023';
  end if;

  -- Match the webhook ledger's lock order (transaction, then intent) to avoid deadlocks.
  select * into v_payment
  from public.payment_transactions
  where id = p_payment_transaction_id
  for update;

  if not found then
    raise exception 'PAYMENT_TRANSACTION_NOT_FOUND' using errcode = 'P0002';
  end if;

  select * into v_intent
  from public.payment_intents
  where id = p_payment_intent_id
  for update;

  if not found then
    raise exception 'PAYMENT_INTENT_NOT_FOUND' using errcode = 'P0002';
  end if;

  if v_intent.order_id <> v_payment.order_id
     or v_intent.customer_id <> v_payment.customer_id
     or v_intent.amount <> v_payment.amount
     or v_intent.currency <> upper(btrim(v_payment.currency::text)) then
    raise exception 'PAYMENT_INTENT_TRANSACTION_MISMATCH'
      using errcode = '22023';
  end if;

  if v_intent.payment_transaction_id is not null
     and v_intent.payment_transaction_id <> v_payment.id then
    raise exception 'PAYMENT_INTENT_ALREADY_LINKED'
      using errcode = '23505';
  end if;

  if v_intent.provider is not null
     and v_intent.provider <> v_payment.provider then
    raise exception 'PAYMENT_PROVIDER_MISMATCH'
      using errcode = '22023';
  end if;

  v_status := case v_payment.payment_status
    when 'created' then 'created'
    when 'requires_action' then 'requires_action'
    when 'processing' then 'processing'
    when 'succeeded' then 'succeeded'
    when 'failed' then 'failed'
    when 'cancelled' then 'cancelled'
    when 'partially_refunded' then 'partially_refunded'
    when 'refunded' then 'refunded'
    else v_intent.status
  end;

  update public.payment_intents
  set payment_transaction_id = v_payment.id,
      provider = coalesce(provider, v_payment.provider),
      status = v_status,
      updated_at = now()
  where id = v_intent.id
  returning * into v_intent;

  return jsonb_build_object(
    'payment_intent_id', v_intent.id,
    'payment_transaction_id', v_payment.id,
    'status', v_intent.status,
    'linked', true
  );
end;
$$;

revoke all on function public.link_payment_transaction_to_intent(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.link_payment_transaction_to_intent(uuid, uuid)
  to service_role;

comment on column public.payment_intents.payment_transaction_id is
  'Unique link to the authoritative provider payment transaction ledger row.';
comment on function public.link_payment_transaction_to_intent(uuid, uuid) is
  'Service-only link operation. Verifies order, buyer, exact amount and currency before connecting a provider transaction to its originating intent.';
