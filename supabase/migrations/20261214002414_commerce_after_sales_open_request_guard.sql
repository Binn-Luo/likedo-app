create unique index if not exists order_return_requests_one_open_per_item_idx
on public.order_return_requests (order_item_id)
where request_status not in ('seller_rejected','rejected','refunded','closed','cancelled');