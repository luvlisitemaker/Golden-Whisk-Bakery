create table if not exists public.reviews (
  id uuid primary key default gen_random_uuid(),
  display_name text not null check (char_length(btrim(display_name)) between 2 and 48),
  rating smallint not null check (rating between 1 and 5),
  review_text text not null check (char_length(btrim(review_text)) between 10 and 1000),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  constraint reviews_expire_after_24_hours
    check (expires_at = created_at + interval '24 hours')
);

create or replace function public.set_review_expiration()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.created_at := now();
  new.expires_at := new.created_at + interval '24 hours';
  return new;
end;
$$;

drop trigger if exists set_review_expiration on public.reviews;
create trigger set_review_expiration
before insert on public.reviews
for each row execute function public.set_review_expiration();

alter table public.reviews enable row level security;

drop policy if exists "Anyone can read unexpired reviews" on public.reviews;
create policy "Anyone can read unexpired reviews"
on public.reviews
for select
to anon
using (expires_at > now());

drop policy if exists "Anyone can submit a valid review" on public.reviews;
create policy "Anyone can submit a valid review"
on public.reviews
for insert
to anon
with check (
  char_length(btrim(display_name)) between 2 and 48
  and rating between 1 and 5
  and char_length(btrim(review_text)) between 10 and 1000
);

grant usage on schema public to anon;
grant select (id, display_name, rating, review_text, created_at, expires_at)
  on table public.reviews to anon;
grant insert (display_name, rating, review_text)
  on table public.reviews to anon;
revoke update, delete, truncate on table public.reviews from anon, authenticated;

create or replace function public.delete_expired_reviews()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.reviews where expires_at <= now();
$$;

revoke all on function public.delete_expired_reviews() from public, anon, authenticated;

-- Optional cleanup: enable pg_cron in Supabase, then schedule:
-- select cron.schedule(
--   'delete-expired-bakery-reviews',
--   '*/15 * * * *',
--   'select public.delete_expired_reviews()'
-- );
