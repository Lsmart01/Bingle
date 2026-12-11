-- Migration 2 of 3: games and crews.
--
-- Runs after courts and players. Games are one-off sessions; crews are
-- standing groups. Creating either also opens its chat, through plpgsql
-- functions that only look up the chat tables (made in migration 3) when called.
--
-- Anything that touches more than one table goes through a function below, so
-- it all happens at once and can't overfill a game. Those functions check who's
-- calling themselves, then run with full rights.
--
-- Split on 2026-12-11 from the original three migrations with no change to the
-- resulting schema.

-- ---------------------------------------------------------------------------
-- Crews: standing groups of 2–3 looking to make 4
-- ---------------------------------------------------------------------------

create table public.crews (
  id            uuid primary key default gen_random_uuid(),
  name          text not null check (char_length(btrim(name)) between 1 and 40),
  home_court_id uuid not null references public.courts (id),
  format        public.play_format not null,
  play_style    public.play_style not null,
  play_times    public.time_slots,
  is_open       boolean not null default true,  -- still looking
  guest_count   int not null default 0 check (guest_count between 0 and 3),  -- regulars not on Bink
  created_by    uuid references public.players (id) on delete set null,
  created_at    timestamptz not null default now()
);

create table public.crew_members (
  crew_id   uuid not null references public.crews (id) on delete cascade,
  player_id uuid not null references public.players (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (crew_id, player_id)
);
create index crew_members_player on public.crew_members (player_id);

-- ---------------------------------------------------------------------------
-- Games: one-off sessions that need 1–3 more players
-- ---------------------------------------------------------------------------

create table public.games (
  id           uuid primary key default gen_random_uuid(),
  court_id     uuid not null references public.courts (id),
  starts_at    timestamptz not null,
  format       public.play_format not null,
  target_level numeric(2, 1) check (target_level between 2.0 and 8.0),
  play_style   public.play_style,
  note         text check (char_length(note) <= 150),
  host_id      uuid not null references public.players (id) on delete cascade,
  guest_count  int not null default 0 check (guest_count between 0 and 3),  -- already playing, not on Bink
  cancelled_at timestamptz,
  created_at   timestamptz not null default now()
);
create index games_upcoming on public.games (starts_at) where cancelled_at is null;
create index games_court on public.games (court_id, starts_at);

create table public.game_players (
  game_id   uuid not null references public.games (id) on delete cascade,
  player_id uuid not null references public.players (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (game_id, player_id)
);
create index game_players_player on public.game_players (player_id);

-- Singles is 2 players, doubles and mixed are 4.
create function private.game_capacity(f public.play_format) returns int
language sql immutable set search_path = '' as $$
  select case when f = 'singles' then 2 else 4 end;
$$;

-- ---------------------------------------------------------------------------
-- Helpers used by the access rules (they read past RLS, so they're private)
-- ---------------------------------------------------------------------------

create function private.is_game_player(g uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.game_players where game_id = g and player_id = (select auth.uid()));
$$;

create function private.is_crew_member(c uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.crew_members where crew_id = c and player_id = (select auth.uid()));
$$;

revoke execute on function private.is_game_player(uuid), private.is_crew_member(uuid),
  private.game_capacity(public.play_format) from public;
grant execute on function private.is_game_player(uuid), private.is_crew_member(uuid),
  private.game_capacity(public.play_format) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Access rules
-- ---------------------------------------------------------------------------


alter table public.crews enable row level security;
alter table public.crew_members enable row level security;
alter table public.games enable row level security;
alter table public.game_players enable row level security;

-- Signed-out visitors can browse, so crews and upcoming games are public.
create policy "Anyone can read crews" on public.crews
  for select to anon, authenticated using (true);
create policy "Anyone can read crew members" on public.crew_members
  for select to anon, authenticated using (true);
create policy "Members edit their crew" on public.crews
  for update to authenticated using (private.is_crew_member(id)) with check (private.is_crew_member(id));

create policy "Anyone reads upcoming games; players read their own" on public.games
  for select to anon, authenticated
  using ((cancelled_at is null and starts_at > now()) or private.is_game_player(id));
create policy "Anyone reads players of games they can see" on public.game_players
  for select to anon, authenticated
  using (exists (select 1 from public.games g where g.id = game_id));
create policy "Hosts edit their game" on public.games
  for update to authenticated using (host_id = (select auth.uid())) with check (host_id = (select auth.uid()));

-- Table privileges: reading is governed by the policies above. All writes go
-- through the functions below, except editing a crew or game, which is
-- limited to these columns.
revoke all on public.crews, public.crew_members, public.games, public.game_players
  from anon, authenticated;
grant select on public.crews, public.crew_members, public.games, public.game_players to anon, authenticated;
grant update (name, home_court_id, format, play_style, play_times, is_open) on public.crews to authenticated;
grant update (starts_at, target_level, play_style, note) on public.games to authenticated;

-- ---------------------------------------------------------------------------
-- Games
-- ---------------------------------------------------------------------------

create function public.create_game(
  p_court_id uuid,
  p_starts_at timestamptz,
  p_format public.play_format,
  p_target_level numeric default null,
  p_play_style public.play_style default null,
  p_note text default null,
  p_guest_count int default 0
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
  new_id uuid;
  conv uuid;
begin
  if p_starts_at <= now() then
    raise exception 'A game has to start in the future.' using errcode = 'check_violation';
  end if;
  if 1 + coalesce(p_guest_count, 0) >= private.game_capacity(p_format) then
    raise exception 'That game is already full.' using errcode = 'check_violation';
  end if;

  insert into public.games (court_id, starts_at, format, target_level, play_style, note, host_id, guest_count)
  values (p_court_id, p_starts_at, p_format, p_target_level, p_play_style, nullif(btrim(p_note), ''), me,
          coalesce(p_guest_count, 0))
  returning id into new_id;

  insert into public.game_players (game_id, player_id) values (new_id, me);
  insert into public.conversations (kind, game_id) values ('game', new_id) returning id into conv;
  perform private.add_to_conversation(conv, me);
  return new_id;
end $$;

create function public.cancel_game(p_game_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
begin
  update public.games set cancelled_at = now()
   where id = p_game_id and host_id = me and cancelled_at is null;
  if not found then
    raise exception 'Only the host can cancel this game.' using errcode = '42501';
  end if;
  update public.join_requests set status = 'declined', responded_at = now()
   where game_id = p_game_id and status = 'pending';
  return true;
end $$;

create function public.leave_game(p_game_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
begin
  if exists (select 1 from public.games where id = p_game_id and host_id = me) then
    raise exception 'Hosts can''t leave their own game. Cancel it instead.' using errcode = 'check_violation';
  end if;
  delete from public.game_players where game_id = p_game_id and player_id = me;
  if not found then
    raise exception 'You''re not in this game.' using errcode = 'check_violation';
  end if;
  delete from public.conversation_members
   where player_id = me and conversation_id = (select id from public.conversations where game_id = p_game_id);
  return true;
end $$;

-- ---------------------------------------------------------------------------
-- Crews
-- ---------------------------------------------------------------------------

create function public.create_crew(
  p_name text,
  p_home_court_id uuid,
  p_format public.play_format,
  p_play_style public.play_style,
  p_play_times text[] default '{}',
  p_guest_count int default 1
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
  new_id uuid;
  conv uuid;
begin
  -- A crew starts with 2 or 3 people (you plus regulars who aren't on Bink).
  if coalesce(p_guest_count, 0) not between 1 and 2 then
    raise exception 'A crew starts with 2 or 3 players: you plus 1 or 2 others.' using errcode = 'check_violation';
  end if;

  insert into public.crews (name, home_court_id, format, play_style, play_times, guest_count, created_by)
  values (btrim(p_name), p_home_court_id, p_format, p_play_style, coalesce(p_play_times, '{}'), p_guest_count, me)
  returning id into new_id;

  insert into public.crew_members (crew_id, player_id) values (new_id, me);
  insert into public.conversations (kind, crew_id) values ('crew', new_id) returning id into conv;
  perform private.add_to_conversation(conv, me);
  return new_id;
end $$;

create function public.set_crew_open(p_crew_id uuid, p_is_open boolean) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
begin
  if not exists (select 1 from public.crew_members where crew_id = p_crew_id and player_id = me) then
    raise exception 'Only crew members can change this.' using errcode = '42501';
  end if;
  update public.crews set is_open = p_is_open where id = p_crew_id;
  return true;
end $$;

create function public.leave_crew(p_crew_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
begin
  perform 1 from public.crews where id = p_crew_id for update;
  delete from public.crew_members where crew_id = p_crew_id and player_id = me;
  if not found then
    raise exception 'You''re not in this crew.' using errcode = 'check_violation';
  end if;
  delete from public.conversation_members
   where player_id = me and conversation_id = (select id from public.conversations where crew_id = p_crew_id);
  -- The last Bink member leaving ends the crew.
  if not exists (select 1 from public.crew_members where crew_id = p_crew_id) then
    delete from public.crews where id = p_crew_id;
  end if;
  return true;
end $$;

-- Only signed-in users can call the write functions.
revoke execute on function
  public.create_game(uuid, timestamptz, public.play_format, numeric, public.play_style, text, int),
  public.cancel_game(uuid), public.leave_game(uuid),
  public.create_crew(text, uuid, public.play_format, public.play_style, text[], int),
  public.set_crew_open(uuid, boolean), public.leave_crew(uuid)
  from public, anon;
grant execute on function
  public.create_game(uuid, timestamptz, public.play_format, numeric, public.play_style, text, int),
  public.cancel_game(uuid), public.leave_game(uuid),
  public.create_crew(text, uuid, public.play_format, public.play_style, text[], int),
  public.set_crew_open(uuid, boolean), public.leave_crew(uuid)
  to authenticated;

-- ---------------------------------------------------------------------------
-- Reads
-- ---------------------------------------------------------------------------
--
-- Read functions. Each returns everything one screen needs as JSON, in one
-- round trip. They run as the caller, so every access rule still applies,
-- and signed-out visitors get the public parts.
--
-- The "for you" ranking itself happens in TypeScript
-- (features/matching/scoring/); for_you_inputs() just gathers what it needs.

-- Everything the directory ranking needs, from the caller's point of view.
create function public.for_you_inputs() returns jsonb
language sql stable security invoker set search_path = '' as $$
  with
  me as (select auth.uid() as id),
  upcoming_games as (
    select g.* from public.games g
    where g.cancelled_at is null and g.starts_at > now()
  ),
  open_crews as (
    select c.* from public.crews c where c.is_open
  ),
  people as (  -- the directory, plus anyone in an open crew or upcoming game
    select d.id from public.directory_players d
    union
    select cm.player_id from public.crew_members cm join open_crews c on c.id = cm.crew_id
    union
    select gp.player_id from public.game_players gp join upcoming_games g on g.id = gp.game_id
  )
  select jsonb_build_object(
    'viewer', private.viewer_profile(),
    'players', coalesce((
      select jsonb_agg(to_jsonb(c))
      from public.player_cards c where c.id in (select id from people)
    ), '[]'),
    'directory_player_ids', coalesce((select jsonb_agg(d.id) from public.directory_players d), '[]'),
    'crews', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'name', c.name, 'home_court_id', c.home_court_id, 'format', c.format,
        'play_style', c.play_style, 'play_times', to_jsonb(c.play_times::text[]), 'is_open', c.is_open,
        'guest_count', c.guest_count,
        'member_ids', coalesce((select jsonb_agg(m.player_id order by m.joined_at)
                                from public.crew_members m where m.crew_id = c.id), '[]')))
      from open_crews c
    ), '[]'),
    'games', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', g.id, 'court_id', g.court_id, 'starts_at', g.starts_at, 'format', g.format,
        'target_level', g.target_level, 'play_style', g.play_style, 'note', g.note,
        'host_id', g.host_id, 'guest_count', g.guest_count,
        'player_ids', coalesce((select jsonb_agg(gp.player_id order by gp.joined_at)
                                from public.game_players gp where gp.game_id = g.id), '[]')))
      from upcoming_games g
    ), '[]'),
    'courts', coalesce((
      select jsonb_agg(jsonb_build_object('id', ct.id, 'name', ct.name, 'area', ct.area))
      from public.courts ct
    ), '[]'),
    'hill_streaks', coalesce((
      select jsonb_agg(jsonb_build_object('court_id', h.court_id, 'player_id', h.player_id, 'streak', h.streak))
      from public.hill_streaks h
    ), '[]'),
    'blocked_ids', coalesce((
      select jsonb_agg(b.blocked_id) from public.blocks b where b.blocker_id = (select id from me)
    ), '[]')
  );
$$;

-- All courts, for the map.
create function public.list_courts() returns jsonb
language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', ct.id, 'slug', ct.slug, 'name', ct.name, 'address', ct.address, 'municipality', ct.municipality,
    'area', ct.area, 'latitude', ct.latitude, 'longitude', ct.longitude, 'court_count', ct.court_count,
    'is_indoor', ct.is_indoor,
    'open_game_count', (select count(*) from public.games g
                        where g.court_id = ct.id and g.cancelled_at is null and g.starts_at > now())
  ) order by ct.name), '[]')
  from public.courts ct;
$$;

-- One court on the map: its players, king of the hill and upcoming games.
-- The player list only has people who let the caller see their courts, so
-- it's empty for signed-out visitors. The hill's kings are always shown.
create function public.court_detail(p_court_id uuid) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'court', jsonb_build_object(
      'id', ct.id, 'slug', ct.slug, 'name', ct.name, 'address', ct.address, 'municipality', ct.municipality,
      'area', ct.area, 'latitude', ct.latitude, 'longitude', ct.longitude, 'court_count', ct.court_count,
      'is_indoor', ct.is_indoor),
    'players', coalesce((
      select jsonb_agg(to_jsonb(d) || jsonb_build_object('is_home', d.home_court_id is not distinct from ct.id)
                       order by d.home_court_id is not distinct from ct.id desc, d.open_to_play desc,
                                d.last_active_on desc, d.name)
      from public.directory_players d
      where ct.id = any (d.court_ids)
    ), '[]'),
    -- One king in singles, two in doubles. Null if nobody holds the hill yet.
    'hill', (
      select jsonb_build_object('players', jsonb_agg(to_jsonb(c) order by c.name), 'streak', max(h.streak))
      from public.hill_streaks h join public.player_cards c on c.id = h.player_id
      where h.court_id = ct.id
      having count(*) > 0
    ),
    'games', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', g.id, 'starts_at', g.starts_at, 'format', g.format, 'target_level', g.target_level,
        'play_style', g.play_style, 'note', g.note, 'host_id', g.host_id, 'guest_count', g.guest_count,
        'player_ids', coalesce((select jsonb_agg(gp.player_id) from public.game_players gp where gp.game_id = g.id), '[]'))
        order by g.starts_at)
      from public.games g
      where g.court_id = ct.id and g.cancelled_at is null and g.starts_at > now()
    ), '[]')
  )
  from public.courts ct
  where ct.id = p_court_id;
$$;

grant execute on function public.for_you_inputs(), public.list_courts(), public.court_detail(uuid)
  to anon, authenticated;
