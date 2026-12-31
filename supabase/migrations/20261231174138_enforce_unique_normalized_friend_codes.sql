-- Ensure an Among Us Friend Code can belong to only one linked account.
-- Normalize whitespace and letter casing so visually equivalent codes collide.
create unique index if not exists eouser_site_identities_friend_code_normalized_uidx
  on public.eouser_site_identities (lower(btrim(friend_code)));
