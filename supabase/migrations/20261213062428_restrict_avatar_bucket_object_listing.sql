
drop policy if exists "avatar images public read" on storage.objects;

create policy "avatar images public read without listing"
on storage.objects
for select
to public
using (
  bucket_id = 'avatars'
  and storage.allow_any_operation(
    array['object.get_authenticated_info', 'object.get_authenticated']
  )
);
