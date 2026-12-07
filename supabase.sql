-- Révisions BTS : base de données (à coller dans Supabase > SQL Editor > Run)

create table if not exists players (
  id uuid primary key,
  secret uuid not null,
  pseudo text,
  progress jsonb not null default '{}',
  survival jsonb not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Personne ne lit ni n'écrit la table directement : tout passe par les fonctions ci-dessous.
alter table players enable row level security;
revoke all on players from anon, authenticated;

-- Enregistre l'avancement d'un appareil (seul l'appareil qui connaît le secret peut modifier sa ligne)
create or replace function save_player(p_id uuid, p_secret uuid, p_pseudo text, p_progress jsonb, p_survival jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into players (id, secret, pseudo, progress, survival)
  values (p_id, p_secret, left(p_pseudo, 20), coalesce(p_progress, '{}'), coalesce(p_survival, '{}'))
  on conflict (id) do update
    set pseudo = left(excluded.pseudo, 20),
        progress = excluded.progress,
        survival = excluded.survival,
        updated_at = now()
    where players.secret = p_secret;
end $$;

-- Récupère l'avancement d'un appareil
create or replace function get_player(p_id uuid, p_secret uuid)
returns table (pseudo text, progress jsonb, survival jsonb)
language sql security definer set search_path = public as $$
  select pseudo, progress, survival from players where id = p_id and secret = p_secret;
$$;

-- Classement du mode survie (seulement les joueurs qui ont choisi un pseudo)
create or replace function leaderboard()
returns table (id uuid, pseudo text, survival jsonb)
language sql security definer set search_path = public as $$
  select id, pseudo, survival from players where pseudo is not null and survival <> '{}'::jsonb;
$$;

-- Statistiques pour la page admin, protégées par mot de passe
-- Remplace MOT_DE_PASSE par ton mot de passe avant de lancer ce bloc (il n'est jamais écrit dans le dépôt).
drop function if exists stats();
create or replace function stats(p_pass text)
returns table (total bigint, actifs_7j bigint, actifs_24h bigint, avec_pseudo bigint)
language plpgsql security definer set search_path = public as $$
begin
  if p_pass is distinct from 'MOT_DE_PASSE' then
    raise exception 'mot de passe incorrect' using errcode = '28000';
  end if;
  return query
  select count(*),
         count(*) filter (where updated_at > now() - interval '7 days'),
         count(*) filter (where updated_at > now() - interval '24 hours'),
         count(*) filter (where pseudo is not null)
  from players;
end $$;

grant execute on function save_player(uuid, uuid, text, jsonb, jsonb) to anon;
grant execute on function get_player(uuid, uuid) to anon;
grant execute on function leaderboard() to anon;
grant execute on function stats(text) to anon;

-- Ton record actuel (repris de l'ancienne version de l'appli)
insert into players (id, secret, pseudo, survival)
values (gen_random_uuid(), gen_random_uuid(), 'lys', '{"strat": 110, "multi": 11}')
on conflict do nothing;
