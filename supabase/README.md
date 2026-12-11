# Supabase

Bink's database: tables, access rules and functions, as Supabase migrations.

| File | What's in it |
|---|---|
| `migrations/20261211120000_courts_players.sql` | 1. Courts, players, the courts each player uses, blocking, last active, Champion of the Court (`hill_matches`) |
| `migrations/20261211120100_games_crews.sql` | 2. Games and crews, their write functions, the "for you" inputs and the court reads |
| `migrations/20261211120200_requests_chat.sql` | 3. Requests (join a game or crew, or ask a player to play), chat, and the game, crew, profile, request and chat reads |
| `seed.sql` | Local development data: the real Victoria courts (approximate coordinates) and 30 made-up players, 2 crews, 3 games |

They run in that order: games and crews point at courts and players, and requests and chat point at all of them. Each file holds its tables, their access rules, their functions and the reads that only need tables from that file or an earlier one. On 2026-12-11 these replaced the original three files (`20261124120000_core`, `…120100_crews_games_chat`, `…120200_reads`). The schema they build is identical; only the grouping changed.

The design is in `docs/superpowers/specs/2026-11-24-matchmaking-design.md` and `2026-11-24-supabase-backend-design.md`.

## How it fits together

- **Every read and write is a database function**, called with `supabase.rpc(...)`. The TypeScript wrappers are in `features/matching/data.ts`, `features/matching/chat.ts`, `features/events-map/data.ts` and `features/king-of-the-hill/data.ts`. Pass them a Supabase client signed in as the player.
- **The "for you" ranking runs in TypeScript** (`features/matching/scoring/`). The database function `for_you_inputs()` gathers what it needs in one call. All the weights are in `features/matching/scoring/settings.ts`.
- **Privacy.** Only you can read your own `players` row (birth date, match preferences) and your own `player_courts` rows. Everyone else sees `player_cards`, which shows age instead of birth date. `directory_players` is the same minus you and anyone blocked in either direction. Phone numbers and emails are never stored on profiles.
- **Courts on cards.** Which courts someone plays at shows only to signed-in players who aren't blocked either way, and only to connections (people who share a chat) if the player set `courts_visibility = 'connections'`. Otherwise `home_court_id` is null and `court_ids` empty.
- **Signed-out visitors** can browse the directory, courts, crews and games, but not who plays at which court. Asking to play or join, posting and chat need a sign-in.

Supabase's security advisor will flag `player_cards`, `directory_players` and `hill_streaks` as "security definer views". That's intentional: it's how age is shown while birth date stays hidden. All three are read-only for every role, and the tests check that.

## Testing (no Supabase or Docker needed)

```
npm test
```

This runs the real migrations in PGlite, an in-memory Postgres. A small stand-in for Supabase's `auth` schema and roles is in `tests/db/supabase-stubs.sql`. The tests sign in as different players and check the access rules, every write function, the chat rules, blocking, and the directory built from the seed data. GitHub runs them on every push.

## The live project

The live project is **Bink** (project ref `kbvyicgqpqegutlmwpxj`, region West US (Oregon)). The original three migrations are applied; `seed.sql` is not. After the 2026-12-11 split, live needs the one-time record update below. Its URL and public key are in **Project Settings → API**.

## Working with the live project from the repo

The Supabase CLI is a dev dependency, so `npm install` brings it in. `supabase/config.jsonc` is its config. Link once per machine:

```
npx supabase login
npx supabase link --project-ref kbvyicgqpqegutlmwpxj
```

`link` asks for the database password (**Project Settings → Database**). Type it in the terminal; never put it in a file. Then:

| Command | What it does |
|---|---|
| `npm run db:status` | Lists which migrations are in the repo and which are applied live |
| `npm run db:diff` | Shows anything changed live that isn't in a migration (for example, edits made in the dashboard) |
| `npm run db:push` | Applies new migration files to the live project |
| `npm run db:types` | Writes TypeScript types for the live tables to `shared/supabase/database.types.ts` |

Change tables only by adding a new file in `migrations/` (never edit one that's already applied), run `npm test`, then `npm run db:push`. Use the dashboard's Table Editor for rows, not for columns or tables.

### One-time step after the 2026-12-11 split

Live already has every table, built by the original three files. Supabase keeps a record of which migration files it has applied, and that record still lists the old names. Update the record so it matches the new files. This changes no tables or data. **Don't run `db:push` before this**, or it will try to build the tables again and fail.

```
npx supabase migration repair --remote --status reverted 20261124120000 20261124120100 20261124120200
npx supabase migration repair --remote --status applied 20261211120000 20261211120100 20261211120200
npm run db:status   # should list the three new files as applied, and nothing else
npm run db:diff     # should report no changes
```

A map of every table, how they link and who can read or change each one is in `design/database-map.html`.

## Connecting a real Supabase project

1. Create a project at supabase.com. Choose the Canada (Central) region if it's offered.
2. Install the Supabase CLI. Then, from this folder's parent, run `supabase init` (only once, to create `supabase/config.toml`) and `supabase link --project-ref <your-project-ref>`.
3. Run `supabase db push` to apply the migrations. Don't push `seed.sql` to the live project.
4. In the dashboard under **Authentication → Providers**, turn on email sign-in.
5. Create `.env.local` in the project root with the values from **Project Settings → API**:

   ```
   NEXT_PUBLIC_SUPABASE_URL=https://<your-project-ref>.supabase.co
   NEXT_PUBLIC_SUPABASE_ANON_KEY=<the anon / publishable key>
   ```

   Never put the `service_role` key in a `NEXT_PUBLIC_` variable.
6. Add the same two variables to Cloudflare as build variables (see Deploying in the main README). They're baked in when the site is built.

`createBinkClient()` in `shared/supabase/client.ts` reads these variables. Server-side sessions for signed-in players (cookies via `@supabase/ssr`) come with the sign-in screens.

For local development with the full Supabase stack (needs Docker), run `supabase start`, then `supabase db reset`, which applies the migrations and the seed. Seed players sign in as `player-01@bink.test` to `player-30@bink.test` with a magic link from the local inbox; they have no password.

## Before launch

- Geocode the courts. The seed coordinates are approximate, because the court research found no source for them.
- Strict mode is off (`strictMode` in `features/matching/scoring/settings.ts`). Turn it on once a typical player has 30+ people scoring 60 or more.
- The free plan pauses a project after a week with no activity. Restore it from the dashboard if that happens, and move to a paid plan before launch.
- On a paid plan, keep **Spend Cap** on (Organization settings → Billing). With it on, Supabase restricts the project when it goes over the plan's quotas instead of billing for the extra. Compute upgrades and add-ons are still billed. Turn it off only on purpose, after setting up usage alerts.
