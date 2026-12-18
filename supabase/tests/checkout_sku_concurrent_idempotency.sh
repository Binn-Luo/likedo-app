#!/usr/bin/env bash
set -euo pipefail

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

checkout_sql="select public.checkout_create_orders(
  '10000000-0000-0000-0000-000000000001',
  '11000000-0000-0000-0000-000000000001',
  'dddddddd-dddd-4ddd-8ddd-dddddddddddd'
);"

psql -X -qAt -v ON_ERROR_STOP=1 -c "$checkout_sql" >"$tmpdir/first.json" 2>"$tmpdir/first.err" &
first_pid=$!

# Wait until session one is inside pg_sleep after it has acquired the
# customer-scoped idempotency advisory lock.
first_sleeping=0
for _ in $(seq 1 100); do
  first_sleeping="$(psql -X -qAt -v ON_ERROR_STOP=1 -c "select count(*) from pg_stat_activity where datname=current_database() and state='active' and wait_event='PgSleep' and query like '%checkout_create_orders%';")"
  if [[ "$first_sleeping" -ge 1 ]]; then break; fi
  sleep 0.1
done
if [[ "$first_sleeping" -lt 1 ]]; then
  echo "FIRST_CHECKOUT_DID_NOT_ENTER_DELAY_WINDOW" >&2
  exit 1
fi

# Start the same request while session one still owns the advisory lock.
psql -X -qAt -v ON_ERROR_STOP=1 -c "$checkout_sql" >"$tmpdir/second.json" 2>"$tmpdir/second.err" &
second_pid=$!

second_waiting=0
for _ in $(seq 1 100); do
  second_waiting="$(psql -X -qAt -v ON_ERROR_STOP=1 -c "select count(*) from pg_stat_activity where datname=current_database() and state='active' and wait_event='advisory' and query like '%checkout_create_orders%';")"
  if [[ "$second_waiting" -ge 1 ]]; then break; fi
  sleep 0.1
done
if [[ "$second_waiting" -lt 1 ]]; then
  echo "SECOND_CHECKOUT_DID_NOT_WAIT_ON_IDEMPOTENCY_LOCK" >&2
  exit 1
fi

wait "$first_pid"
wait "$second_pid"

if [[ "$(cat "$tmpdir/first.json")" != "$(cat "$tmpdir/second.json")" ]]; then
  echo "CONCURRENT_RETRY_RETURNED_DIFFERENT_ORDERS" >&2
  cat "$tmpdir/first.err" "$tmpdir/second.err" >&2
  exit 1
fi

psql -X -v ON_ERROR_STOP=1 <<'SQL'
do $$
begin
  if (select count(*) from public.orders) <> 1
     or (select count(*) from public.order_items) <> 1
     or (select stock_quantity from public.product_variants
         where id='61000000-0000-0000-0000-000000000006') <> 3
     or exists (select 1 from public.cart_items) then
    raise exception 'CONCURRENT_IDEMPOTENCY_CREATED_DUPLICATE_ORDER_OR_STOCK_RESERVATION';
  end if;
end;
$$;
select 'checkout_concurrent_idempotency_passed' as result;
SQL
