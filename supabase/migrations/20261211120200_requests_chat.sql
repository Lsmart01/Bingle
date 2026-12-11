-- Migration 3 of 3: requests and chat.
--
-- Runs last, because a request points at a game, a crew or a player, and a
-- chat belongs to a game, a crew or a pair of players. One table holds every
-- ask: join a game, join a crew, or ask a player to play. Accepting one adds
-- the player and opens or joins the chat.
--
-- The game, crew and profile read functions are here too, because they show
-- your request status and the chat id.
--
-- Split on 2026-12-11 from the original three migrations with no change to the
-- resulting schema.

-- ---------------------------------------------------------------------------
-- Requests: ask to join a crew or game, or ask a player to play
-- ---------------------------------------------------------------------------

create type public.request_status as enum ('pending', 'accepted', 'declined');

create table public.join_requests (
  id           uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.players (id) on delete cascade,
  game_id      uuid references public.games (id) on delete cascade,
  crew_id      uuid references public.crews (id) on delete cascade,
  player_id    uuid references public.players (id) on delete cascade,  -- a play request
  status       public.request_status not null default 'pending',
  created_at   timestamptz not null default now(),
  responded_at timestamptz,
  check (num_nonnulls(game_id, crew_id, player_id) = 1),
  check (player_id is distinct from requester_id)
);
create unique index join_requests_one_pending_game on public.join_requests (requester_id, game_id)
  where status = 'pending' and game_id is not null;
create unique index join_requests_one_pending_crew on public.join_requests (requester_id, crew_id)
  where status = 'pending' and crew_id is not null;
create unique index join_requests_one_pending_player on public.join_requests (requester_id, player_id)
  where status = 'pending' and player_id is not null;
create index join_requests_game on public.join_requests (game_id) where game_id is not null;
create index join_requests_crew on public.join_requests (crew_id) where crew_id is not null;
create index join_requests_player on public.join_requests (player_id) where player_id is not null;

-- ---------------------------------------------------------------------------
-- Chat
-- ---------------------------------------------------------------------------

create type public.conversation_kind as enum ('direct', 'game', 'crew');

create table public.conversations (
  id         uuid primary key default gen_random_uuid(),
  kind       public.conversation_kind not null,
  game_id    uuid unique references public.games (id) on delete cascade,
  crew_id    uuid unique references public.crews (id) on delete cascade,
  direct_key text unique,  -- '<smaller id>:<larger id>' for one-to-one chats
  created_at timestamptz not null default now(),
  check ((kind = 'game') = (game_id is not null)),
  check ((kind = 'crew') = (crew_id is not null)),
  check ((kind = 'direct') = (direct_key is not null))
);

create table public.conversation_members (
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  player_id       uuid not null references public.players (id) on delete cascade,
  joined_at       timestamptz not null default now(),
  primary key (conversation_id, player_id)
);
create index conversation_members_player on public.conversation_members (player_id);

create table public.messages (
  id              bigint generated always as identity primary key,
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  sender_id       uuid not null default auth.uid() references public.players (id) on delete cascade,
  body            text not null check (char_length(btrim(body)) between 1 and 2000),
  sent_at         timestamptz not null default now()
);
create index messages_conversation on public.messages (conversation_id, id desc);

-- ---------------------------------------------------------------------------
-- Helpers used by the access rules (they read past RLS, so they're private)
-- ---------------------------------------------------------------------------

create function private.is_conversation_member(c uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.conversation_members where conversation_id = c and player_id = (select auth.uid()));
$$;

-- You can post if you're a member, the game isn't cancelled, and, in a
-- one-to-one chat, neither of you has blocked the other.
create function private.can_post(c uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
    from public.conversations conv
    join public.conversation_members me
      on me.conversation_id = conv.id and me.player_id = (select auth.uid())
    left join public.games g on g.id = conv.game_id
    where conv.id = c
      and g.cancelled_at is null
      and not (conv.kind = 'direct' and exists (
        select 1 from public.conversation_members other
        where other.conversation_id = conv.id
          and other.player_id <> me.player_id
          and private.is_blocked_between(other.player_id, me.player_id)))
  );
$$;

revoke execute on function private.is_conversation_member(uuid), private.can_post(uuid) from public;
grant execute on function private.is_conversation_member(uuid), private.can_post(uuid) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Access rules
-- ---------------------------------------------------------------------------


alter table public.join_requests enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;

create policy "Players see requests they sent or that are for them" on public.join_requests
  for select to authenticated
  using (
    requester_id = (select auth.uid())
    or player_id = (select auth.uid())
    or (game_id is not null and exists (select 1 from public.games g where g.id = game_id and g.host_id = (select auth.uid())))
    or (crew_id is not null and private.is_crew_member(crew_id))
  );

create policy "Members read their conversations" on public.conversations
  for select to authenticated using (private.is_conversation_member(id));
create policy "Members see who's in their conversations" on public.conversation_members
  for select to authenticated using (private.is_conversation_member(conversation_id));
-- In a group chat you don't see messages from someone you've blocked.
create policy "Members read messages, minus people they blocked" on public.messages
  for select to authenticated
  using (
    private.is_conversation_member(conversation_id)
    and not exists (select 1 from public.blocks b
                    where b.blocker_id = (select auth.uid()) and b.blocked_id = sender_id)
  );
create policy "Members post where they're allowed" on public.messages
  for insert to authenticated
  with check (sender_id = (select auth.uid()) and private.can_post(conversation_id));

-- Table privileges: reading is governed by the policies above. All writes go
-- through the functions below, except sending a message, which is limited to
-- these columns.
revoke all on public.join_requests, public.conversations, public.conversation_members, public.messages
  from anon, authenticated;
grant select on public.join_requests, public.conversations, public.conversation_members, public.messages
  to authenticated;
-- The public read functions mention these tables, so signed-out visitors need
-- the privilege to run them. With no policy for anon they still see no rows.
grant select on public.join_requests, public.conversations to anon;
grant insert (conversation_id, body) on public.messages to authenticated;

-- Live chat: Supabase Realtime streams new messages to members (it applies the
-- policies above). The publication only exists on Supabase itself.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.messages;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Internal helpers for the write functions
-- ---------------------------------------------------------------------------

create function private.add_to_conversation(c uuid, p uuid) returns void
language sql security definer set search_path = '' as $$
  insert into public.conversation_members (conversation_id, player_id)
  values (c, p) on conflict do nothing;
$$;

-- Opens (or reuses) the one-to-one chat between two players, with both in it.
create function private.open_direct_chat(a uuid, b uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  k text := least(a, b)::text || ':' || greatest(a, b)::text;
  conv uuid;
begin
  insert into public.conversations (kind, direct_key) values ('direct', k)
    on conflict (direct_key) do nothing;
  select id into conv from public.conversations where direct_key = k;
  perform private.add_to_conversation(conv, a);
  perform private.add_to_conversation(conv, b);
  return conv;
end $$;

revoke execute on function private.add_to_conversation(uuid, uuid), private.open_direct_chat(uuid, uuid) from public;

-- ---------------------------------------------------------------------------
-- Requests
-- ---------------------------------------------------------------------------

create function public.request_to_join_game(p_game_id uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
  g public.games;
  existing uuid;
  new_id uuid;
begin
  select * into g from public.games where id = p_game_id;
  if g.id is null or g.cancelled_at is not null or g.starts_at <= now() then
    raise exception 'This game isn''t open any more.' using errcode = 'check_violation';
  end if;
  if exists (select 1 from public.game_players where game_id = g.id and player_id = me) then
    raise exception 'You''re already in this game.' using errcode = 'check_violation';
  end if;
  if (select count(*) from public.game_players where game_id = g.id) + g.guest_count
     >= private.game_capacity(g.format) then
    raise exception 'This game is full.' using errcode = 'check_violation';
  end if;

  select id into existing from public.join_requests
   where requester_id = me and game_id = g.id and status = 'pending';
  if existing is not null then
    return existing;
  end if;

  -- A host who has blocked you never sees your request. You aren't told why.
  insert into public.join_requests (requester_id, game_id, status, responded_at)
  select me, g.id,
         case when b then 'declined'::public.request_status else 'pending' end,
         case when b then now() end
  from (select exists (select 1 from public.blocks where blocker_id = g.host_id and blocked_id = me) as b) x
  returning id into new_id;
  return new_id;
end $$;

create function public.request_to_join_crew(p_crew_id uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
  c public.crews;
  existing uuid;
  new_id uuid;
begin
  select * into c from public.crews where id = p_crew_id;
  if c.id is null or not c.is_open
     or (select count(*) from public.crew_members where crew_id = c.id) + c.guest_count >= 4 then
    raise exception 'This crew isn''t looking for players right now.' using errcode = 'check_violation';
  end if;
  if exists (select 1 from public.crew_members where crew_id = c.id and player_id = me) then
    raise exception 'You''re already in this crew.' using errcode = 'check_violation';
  end if;

  select id into existing from public.join_requests
   where requester_id = me and crew_id = c.id and status = 'pending';
  if existing is not null then
    return existing;
  end if;

  -- Declined silently if any member has blocked you.
  insert into public.join_requests (requester_id, crew_id, status, responded_at)
  select me, c.id,
         case when b then 'declined'::public.request_status else 'pending' end,
         case when b then now() end
  from (select exists (select 1 from public.blocks bl join public.crew_members m on m.player_id = bl.blocker_id
                        where m.crew_id = c.id and bl.blocked_id = me) as b) x
  returning id into new_id;
  return new_id;
end $$;

-- If they've already asked you, your request answers theirs: both are
-- accepted and the one-to-one chat opens.
create function public.request_to_play(p_player_id uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
  existing uuid;
  theirs uuid;
  new_id uuid;
begin
  if p_player_id = me then
    raise exception 'You can''t send a play request to yourself.' using errcode = 'check_violation';
  end if;
  if not exists (select 1 from public.players where id = p_player_id) then
    raise exception 'That player doesn''t exist.' using errcode = 'check_violation';
  end if;
  if exists (select 1 from public.blocks where blocker_id = me and blocked_id = p_player_id) then
    raise exception 'Unblock this player before asking them to play.' using errcode = 'check_violation';
  end if;

  -- Two players asking each other at the same moment would otherwise each
  -- miss the other's request and both sit waiting. This lock makes requests
  -- between the same two players take turns, so the second always sees the first.
  perform pg_advisory_xact_lock(
    hashtextextended('play:' || least(me, p_player_id)::text || ':' || greatest(me, p_player_id)::text, 0));

  select id into existing from public.join_requests
   where requester_id = me and player_id = p_player_id and status = 'pending';
  if existing is not null then
    return existing;
  end if;

  select id into theirs from public.join_requests
   where requester_id = p_player_id and player_id = me and status = 'pending'
   for update;
  if theirs is not null and not private.is_blocked_between(me, p_player_id) then
    update public.join_requests set status = 'accepted', responded_at = now() where id = theirs;
    perform private.open_direct_chat(me, p_player_id);
    insert into public.join_requests (requester_id, player_id, status, responded_at)
    values (me, p_player_id, 'accepted', now())
    returning id into new_id;
    return new_id;
  end if;

  insert into public.join_requests (requester_id, player_id, status, responded_at)
  select me, p_player_id,
         case when b then 'declined'::public.request_status else 'pending' end,
         case when b then now() end
  from (select exists (select 1 from public.blocks where blocker_id = p_player_id and blocked_id = me) as b) x
  returning id into new_id;
  return new_id;
end $$;

-- Withdraw a request you sent that hasn't been answered.
create function public.cancel_request(p_request_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
begin
  delete from public.join_requests where id = p_request_id and requester_id = me and status = 'pending';
  return found;
end $$;

-- Accept or decline. The game host, any crew member, or the asked player can
-- answer. Accepting adds the requester to the game or crew and its chat, or
-- opens a one-to-one chat for a play request. Returns the conversation id on
-- accept (null on decline).
create function public.respond_to_request(p_request_id uuid, p_accept boolean) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
  r public.join_requests;
  g public.games;
  c public.crews;
  conv uuid;
begin
  select * into r from public.join_requests where id = p_request_id for update;
  -- Careful: every branch must be true/false, never null, or `not (...)` lets anyone through.
  if r.id is null
     or not (
       (r.game_id is not null and exists (select 1 from public.games where id = r.game_id and host_id = me))
       or (r.crew_id is not null and exists (select 1 from public.crew_members where crew_id = r.crew_id and player_id = me))
       or coalesce(r.player_id = me, false)
     ) then
    raise exception 'You can''t answer this request.' using errcode = '42501';
  end if;
  if r.status <> 'pending' then
    raise exception 'This request has already been answered.' using errcode = 'check_violation';
  end if;

  if not p_accept then
    update public.join_requests set status = 'declined', responded_at = now() where id = r.id;
    return null;
  end if;

  if r.game_id is not null then
    select * into g from public.games where id = r.game_id for update;  -- one accept at a time
    if g.cancelled_at is not null or g.starts_at <= now() then
      raise exception 'This game isn''t open any more.' using errcode = 'check_violation';
    end if;
    if (select count(*) from public.game_players where game_id = g.id) + g.guest_count
       >= private.game_capacity(g.format) then
      raise exception 'This game is already full.' using errcode = 'check_violation';
    end if;
    insert into public.game_players (game_id, player_id) values (g.id, r.requester_id) on conflict do nothing;
    select id into conv from public.conversations where game_id = g.id;

  elsif r.crew_id is not null then
    select * into c from public.crews where id = r.crew_id for update;
    if (select count(*) from public.crew_members where crew_id = c.id) + c.guest_count >= 4 then
      raise exception 'This crew is already full.' using errcode = 'check_violation';
    end if;
    insert into public.crew_members (crew_id, player_id) values (c.id, r.requester_id) on conflict do nothing;
    -- A full crew stops looking.
    if (select count(*) from public.crew_members where crew_id = c.id) + c.guest_count >= 4 then
      update public.crews set is_open = false where id = c.id;
    end if;
    select id into conv from public.conversations where crew_id = c.id;

  else
    conv := private.open_direct_chat(r.requester_id, me);
  end if;

  perform private.add_to_conversation(conv, r.requester_id);
  update public.join_requests set status = 'accepted', responded_at = now() where id = r.id;
  return conv;
end $$;

-- ---------------------------------------------------------------------------
-- Chat
-- ---------------------------------------------------------------------------

-- Runs as the caller, so the message rules above decide whether it's allowed.
create function public.send_message(p_conversation_id uuid, p_body text) returns bigint
language plpgsql security invoker set search_path = '' as $$
declare
  new_id bigint;
begin
  insert into public.messages (conversation_id, body)
  values (p_conversation_id, btrim(p_body))
  returning id into new_id;
  return new_id;
end $$;

-- Only signed-in users can call the write functions.
revoke execute on function
  public.request_to_join_game(uuid), public.request_to_join_crew(uuid), public.request_to_play(uuid),
  public.cancel_request(uuid), public.respond_to_request(uuid, boolean), public.send_message(uuid, text)
  from public, anon;
grant execute on function
  public.request_to_join_game(uuid), public.request_to_join_crew(uuid), public.request_to_play(uuid),
  public.cancel_request(uuid), public.respond_to_request(uuid, boolean), public.send_message(uuid, text)
  to authenticated;

-- ---------------------------------------------------------------------------
-- Reads
-- ---------------------------------------------------------------------------

-- One game, with its players' cards. Null if the game doesn't exist or the
-- caller can't see it.
create function public.game_detail(p_game_id uuid) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'id', g.id, 'starts_at', g.starts_at, 'format', g.format, 'target_level', g.target_level,
    'play_style', g.play_style, 'note', g.note, 'host_id', g.host_id, 'guest_count', g.guest_count,
    'cancelled_at', g.cancelled_at,
    'court', jsonb_build_object('id', ct.id, 'name', ct.name, 'area', ct.area, 'address', ct.address),
    'players', coalesce((
      select jsonb_agg(to_jsonb(c) || jsonb_build_object('is_host', c.id = g.host_id) order by gp.joined_at)
      from public.game_players gp join public.player_cards c on c.id = gp.player_id
      where gp.game_id = g.id
    ), '[]'),
    -- Only the people *you* blocked, for the "Are you sure?" warning.
    'blocked_player_names', coalesce((
      select jsonb_agg(c.name)
      from public.game_players gp
      join public.player_cards c on c.id = gp.player_id
      join public.blocks b on b.blocked_id = gp.player_id and b.blocker_id = (select auth.uid())
      where gp.game_id = g.id
    ), '[]'),
    'my_request_status', (
      select r.status from public.join_requests r
      where r.game_id = g.id and r.requester_id = (select auth.uid())
      order by r.created_at desc limit 1
    ),
    'conversation_id', (select conv.id from public.conversations conv where conv.game_id = g.id)
  )
  from public.games g
  join public.courts ct on ct.id = g.court_id
  where g.id = p_game_id;
$$;

-- One crew, with its members' cards.
create function public.crew_detail(p_crew_id uuid) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'id', cr.id, 'name', cr.name, 'format', cr.format, 'play_style', cr.play_style,
    'play_times', to_jsonb(cr.play_times::text[]), 'is_open', cr.is_open, 'guest_count', cr.guest_count,
    'court', jsonb_build_object('id', ct.id, 'name', ct.name, 'area', ct.area, 'address', ct.address),
    'members', coalesce((
      select jsonb_agg(to_jsonb(c) order by m.joined_at)
      from public.crew_members m join public.player_cards c on c.id = m.player_id
      where m.crew_id = cr.id
    ), '[]'),
    'blocked_player_names', coalesce((
      select jsonb_agg(c.name)
      from public.crew_members m
      join public.player_cards c on c.id = m.player_id
      join public.blocks b on b.blocked_id = m.player_id and b.blocker_id = (select auth.uid())
      where m.crew_id = cr.id
    ), '[]'),
    'my_request_status', (
      select r.status from public.join_requests r
      where r.crew_id = cr.id and r.requester_id = (select auth.uid())
      order by r.created_at desc limit 1
    ),
    'conversation_id', (select conv.id from public.conversations conv where conv.crew_id = cr.id)
  )
  from public.crews cr
  join public.courts ct on ct.id = cr.home_court_id
  where cr.id = p_crew_id;
$$;

-- One player's profile. Null if they don't exist or one of you blocked the other.
-- Their courts are empty unless they let you see them (see player_cards).
create function public.player_profile(p_player_id uuid) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select to_jsonb(c) || jsonb_build_object(
    'courts', coalesce((
      select jsonb_agg(jsonb_build_object('id', ct.id, 'name', ct.name, 'is_home', ct.id = c.home_court_id)
                       order by ct.id = c.home_court_id desc, ct.name)
      from public.courts ct
      where ct.id = any (c.court_ids)
    ), '[]'),
    'hill_streaks', coalesce((
      select jsonb_agg(jsonb_build_object('court_id', h.court_id, 'court_name', ct.name, 'streak', h.streak))
      from public.hill_streaks h join public.courts ct on ct.id = h.court_id
      where h.player_id = c.id
    ), '[]'),
    'my_request_status', (
      select r.status from public.join_requests r
      where r.player_id = c.id and r.requester_id = (select auth.uid())
      order by r.created_at desc limit 1
    )
  )
  from public.directory_players c
  where c.id = p_player_id;
$$;

-- Requests waiting on you (incoming) and ones you've sent (outgoing).
create function public.my_requests() returns jsonb
language sql stable security invoker set search_path = '' as $$
  with mine as (
    select r.*,
      case when r.game_id is not null then 'game' when r.crew_id is not null then 'crew' else 'player' end as target_kind
    from public.join_requests r
  )
  select jsonb_build_object(
    'incoming', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id, 'target_kind', r.target_kind, 'game_id', r.game_id, 'crew_id', r.crew_id,
        'created_at', r.created_at, 'requester', to_jsonb(c)) order by r.created_at)
      from mine r join public.player_cards c on c.id = r.requester_id
      where r.status = 'pending' and r.requester_id <> (select auth.uid())
    ), '[]'),
    'outgoing', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id, 'target_kind', r.target_kind, 'game_id', r.game_id, 'crew_id', r.crew_id,
        'player_id', r.player_id, 'status', r.status, 'created_at', r.created_at) order by r.created_at desc)
      from mine r
      where r.requester_id = (select auth.uid())
    ), '[]')
  );
$$;

-- Your conversations, newest activity first.
create function public.my_conversations() returns jsonb
language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(x.j order by x.last_at desc nulls last), '[]')
  from (
    select
      jsonb_build_object(
        'id', conv.id, 'kind', conv.kind, 'game_id', conv.game_id, 'crew_id', conv.crew_id,
        'can_post', private.can_post(conv.id),
        'members', coalesce((
          select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'photo_url', c.photo_url))
          from public.conversation_members m join public.player_cards c on c.id = m.player_id
          where m.conversation_id = conv.id
        ), '[]'),
        'last_message', (
          select jsonb_build_object('id', msg.id, 'sender_id', msg.sender_id, 'body', msg.body, 'sent_at', msg.sent_at)
          from public.messages msg where msg.conversation_id = conv.id
          order by msg.id desc limit 1
        )
      ) as j,
      (select max(msg.sent_at) from public.messages msg where msg.conversation_id = conv.id) as last_at
    from public.conversations conv
  ) x;
$$;

-- Messages in a conversation, oldest first. Pass p_before (a message id) to
-- page back through older ones.
create function public.get_messages(p_conversation_id uuid, p_before bigint default null, p_limit int default 50)
returns jsonb
language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', m.id, 'sender_id', m.sender_id, 'body', m.body, 'sent_at', m.sent_at) order by m.id), '[]')
  from (
    select * from public.messages
    where conversation_id = p_conversation_id and (p_before is null or id < p_before)
    order by id desc
    limit least(greatest(p_limit, 1), 200)
  ) m;
$$;

revoke execute on function public.my_requests(), public.my_conversations(),
  public.get_messages(uuid, bigint, int) from public, anon;
grant execute on function public.my_requests(), public.my_conversations(),
  public.get_messages(uuid, bigint, int) to authenticated;
grant execute on function public.game_detail(uuid), public.crew_detail(uuid), public.player_profile(uuid)
  to anon, authenticated;
