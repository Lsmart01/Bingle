import Link from "next/link";
import { Suspense } from "react";
import { PlayerName } from "@/components/player-name";
import { getViewerId } from "@/shared/auth/test-player";
import { getHillView, type HillView, type PlayerChip } from "../data";
import { daysSince, formatLabel, plain, signed } from "../format";
import { winsToTake } from "../logic";
import type { Format } from "../types";
import { CourtAvatar } from "./court-avatar";
import { PaddleIcon } from "./paddle-badge";
import { PendingGames } from "./pending-games";
import "./cotc.css";

type SearchParams = Promise<{ [key: string]: string | string[] | undefined }>;
type Row = HillView["rows"][number];

/** The expiring-wins tip only shows once it's worth mentioning. */
const MIN_EXPIRING_TO_SHOW = 2;

// Champion of the Court: this is what /hill shows. One leaderboard per court,
// with a Singles / Doubles switch. Charcoal and gold; gold is only for the champion.
export function HillScreen({ searchParams }: { searchParams: SearchParams }) {
  return (
    <div className="cotc">
      <Suspense fallback={<p className="text-(--cc-muted)">Loading the courts…</p>}>
        <Hill searchParams={searchParams} />
      </Suspense>
    </div>
  );
}

async function Hill({ searchParams }: { searchParams: SearchParams }) {
  const params = await searchParams;
  const format: Format = params.mode === "doubles" ? "doubles" : "singles";
  const viewerId = await getViewerId();
  const view = await getHillView(typeof params.court === "string" ? params.court : undefined, format, viewerId);
  const href = (courtId: string, mode: Format) => `/hill?court=${encodeURIComponent(courtId)}&mode=${mode}`;
  const champ = view.rows.find((r) => r.isKing) ?? null;
  const court = plain(view.court.name);

  return (
    <section aria-labelledby="court-name" className="mx-auto max-w-xl pb-[calc(8rem+env(safe-area-inset-bottom))]">
      <h1 id="court-name" className="sr-only">
        Champion of the Court: {court}
      </h1>

      <div className="flex items-center justify-between gap-3">
        <nav aria-label="Courts">
          <ul className="flex flex-wrap gap-1.5">
            {view.courts.map((c) => {
              const on = c.id === view.court.id;
              return (
                <li key={c.id}>
                  <Link
                    href={href(c.id, format)}
                    aria-current={on ? "page" : undefined}
                    className={`block rounded-full border px-2.5 py-1 text-xs font-medium ${
                      on ? "border-(--cc-line) text-white" : "border-transparent text-(--cc-muted) hover:text-white"
                    }`}
                  >
                    {plain(c.name)}
                  </Link>
                </li>
              );
            })}
          </ul>
        </nav>
        {view.court.isSample && (
          <span className="flex-none rounded-full border border-(--cc-line) px-2 py-0.5 text-[11px] text-(--cc-muted)">
            Sample data
          </span>
        )}
      </div>

      <nav aria-label="Singles or doubles" className="mt-3 grid grid-cols-2 rounded-xl bg-(--cc-card) p-1">
        {(["singles", "doubles"] as const).map((m) => {
          const on = m === format;
          return (
            <Link
              key={m}
              href={href(view.court.id, m)}
              aria-current={on ? "page" : undefined}
              className={`rounded-lg py-2.5 text-center text-sm font-bold ${
                on ? "bg-white text-(--cc-bg)" : "text-(--cc-muted) hover:text-white"
              }`}
            >
              {formatLabel(m)}
            </Link>
          );
        })}
      </nav>

      {params.logged === "1" && (
        <p role="status" className="mt-4 rounded-2xl bg-(--cc-card) px-4 py-3 text-sm text-(--cc-muted)">
          <b className="text-white">Game logged.</b> It shows as waiting for confirmation, and counts on the board once the
          other side confirms it.
        </p>
      )}

      <PendingGames toConfirm={view.toConfirm} waiting={view.waiting} />

      {champ && <ChampionCard view={view} champ={champ} court={court} />}
      {champ && <RankCard view={view} champ={champ} viewerId={viewerId} />}

      <div className="mt-8 flex items-baseline justify-between gap-4">
        <h2 className="text-lg font-bold">Leaderboard</h2>
        <span className="text-xs text-(--cc-muted)">Confirmed games, last 30 days</span>
      </div>
      <Board view={view} viewerId={viewerId} />

      <p className="mt-3 text-center text-xs text-(--cc-muted)">Most wins ranks first. Ties go to the better +/−, then whoever got there first.</p>

      <CourtRegular view={view} />

      <div className="pointer-events-none fixed inset-x-0 bottom-0 z-10 flex justify-center px-4 pb-[calc(1.25rem+env(safe-area-inset-bottom))]">
        <Link
          href={`/hill/log?court=${encodeURIComponent(view.court.id)}&mode=${format}`}
          className="pointer-events-auto rounded-full border border-(--cc-line) bg-(--cc-card) px-5 py-2.5 text-sm font-semibold text-white shadow-lg shadow-black/40 hover:border-(--cc-muted)"
        >
          + Log a game
        </Link>
      </div>
    </section>
  );
}

function ChampionCard({ view, champ, court }: { view: HillView; champ: Row; court: string }) {
  const days = view.kingSince ? daysSince(view.kingSince) : 0;
  return (
    <div className="mt-5 flex flex-col items-center rounded-3xl border border-(--cc-gold-line) bg-(--cc-card) px-5 pt-5 pb-4 text-center">
      <div className="flex -space-x-3 pr-3 pb-1">
        {champ.players.map((p) => (
          <CourtAvatar key={p.id} name={p.name} photoUrl={p.photoUrl} size={64} champion />
        ))}
      </div>
      <p className="mt-4 flex items-center gap-1.5 text-[11px] font-bold tracking-[0.08em] whitespace-nowrap text-(--cc-gold) uppercase">
        <PaddleIcon height={14} tilt={0} />
        Champion of {court}
      </p>
      <p className="mt-1.5 max-w-full truncate text-2xl font-extrabold [&_a]:text-white">
        <Names players={champ.players} />
      </p>
      <dl className="mt-5 grid w-full grid-cols-3 gap-2 tabular-nums">
        <Stat label={days === 1 ? "day as champ" : "days as champ"} value={days} />
        <Stat label="record" value={`${champ.wins}–${champ.losses}`} />
        <Stat label="in a row" value={view.champStreak} />
      </dl>
    </div>
  );
}

function Stat({ label, value }: { label: string; value: string | number }) {
  return (
    <div className="flex flex-col-reverse items-center">
      <dt className="text-xs whitespace-nowrap text-(--cc-muted)">{label}</dt>
      <dd className="text-2xl leading-tight font-extrabold text-white">{value}</dd>
    </div>
  );
}

function RankCard({ view, champ, viewerId }: { view: HillView; champ: Row; viewerId: string }) {
  const me = view.viewer;
  if (!me || me.isKing) return null;

  const need = winsToTake(me.wins, champ.wins);
  const pct = champ.wins > 0 ? Math.min(100, Math.round((me.wins / champ.wins) * 100)) : 0;
  const champName = champ.players.map((p) => firstName(plain(p.name))).join(" & ");
  const partner = me.players.find((p) => p.id !== viewerId);
  const you = partner ? `You and ${firstName(plain(partner.name))} are` : "You're";
  const winsWord = (n: number) => `${n} win${n === 1 ? "" : "s"}`;

  return (
    <div className="mt-3 grid gap-4 rounded-3xl border border-(--cc-line) bg-(--cc-card) p-5">
      <p className="truncate text-lg font-bold">
        {view.lostTo ? (
          <>
            {champName} took the paddle <span className="text-(--cc-muted)">·</span> {winsWord(need)} to take it back
          </>
        ) : (
          <>
            {you} #{me.rank} <span className="text-(--cc-muted)">·</span> {winsWord(need)} to take it
          </>
        )}
      </p>
      <div>
        <div className="h-2 overflow-hidden rounded-full bg-(--cc-line)">
          <div className="h-full rounded-full bg-white" style={{ width: `${pct}%` }} />
        </div>
        <div className="mt-2 flex justify-between text-sm text-(--cc-muted) tabular-nums">
          <span>You · {winsWord(me.wins)}</span>
          <span>Champion · {winsWord(champ.wins)}</span>
        </div>
      </div>
      {view.champWinsExpiring >= MIN_EXPIRING_TO_SHOW && (
        <p className="text-sm text-(--cc-muted)">
          {view.champWinsExpiring} of {champName}&apos;s wins {view.champWinsExpiring === 1 ? "expires" : "expire"} this week
        </p>
      )}
      <Link
        href="/players"
        className="flex h-12 items-center justify-center rounded-2xl bg-white font-bold text-(--cc-bg) hover:opacity-90"
      >
        Find a game
      </Link>
    </div>
  );
}

function Board({ view, viewerId }: { view: HillView; viewerId: string }) {
  if (view.rows.length === 0) {
    return (
      <div className="mt-2 rounded-2xl border border-dashed border-(--cc-line) p-6 text-center">
        <p className="font-bold">No confirmed {view.format} games here in the last 30 days.</p>
        <p className="mt-1 text-sm text-(--cc-muted)">Log a game to get the board started. The first winner takes the paddle.</p>
      </div>
    );
  }

  return (
    <div className="mt-2 overflow-hidden rounded-2xl border border-(--cc-line) bg-(--cc-card)">
      <table className="w-full text-left tabular-nums">
        <thead className="text-xs text-(--cc-muted)">
          <tr>
            <th scope="col" className="w-10 py-3 pl-4 font-medium">
              <span className="sr-only">Rank</span>#
            </th>
            <th scope="col" className="py-3 font-medium">
              {view.format === "doubles" ? "Team" : "Player"}
            </th>
            <th scope="col" className="w-10 py-3 text-right font-medium" title="Wins">
              W
            </th>
            <th scope="col" className="w-10 py-3 text-right font-medium" title="Losses">
              L
            </th>
            <th scope="col" className="w-16 py-3 pr-4 text-right font-medium" title="Point difference">
              +/−
            </th>
          </tr>
        </thead>
        <tbody>
          {view.rows.map((row) => {
            const mine = row.players.some((p) => p.id === viewerId);
            return (
              <tr
                key={row.players.map((p) => p.id).join("+")}
                className={`border-t border-(--cc-line) ${mine ? "bg-(--cc-you)" : ""}`}
              >
                <td className={`py-4 pl-4 font-extrabold ${row.isKing ? "text-(--cc-gold)" : "text-(--cc-muted)"}`}>
                  {row.rank}
                </td>
                <td className="py-4">
                  <div className="flex items-center gap-4">
                    <div className="flex flex-none -space-x-2 pr-1.5">
                      {row.players.map((p) => (
                        <CourtAvatar key={p.id} name={p.name} photoUrl={p.photoUrl} size={34} champion={row.isKing} />
                      ))}
                    </div>
                    <span className="flex min-w-0 flex-wrap items-center gap-x-2 gap-y-1 text-[15px] leading-snug">
                      <span className="[&_a]:text-white">
                        <Names players={row.players} />
                        {mine && <span className="text-(--cc-muted)"> (you)</span>}
                      </span>
                      {row.players.some((p) => p.flame) && (
                        <span className="rounded-full border border-(--cc-line) px-2 py-0.5 text-[11px] text-(--cc-muted)">
                          3 in a row
                        </span>
                      )}
                    </span>
                  </div>
                </td>
                <td className="py-4 text-right text-lg font-extrabold">{row.wins}</td>
                <td className="py-4 text-right text-(--cc-muted)">{row.losses}</td>
                <td className="py-4 pr-4 text-right text-(--cc-muted)">{signed(row.pointDiff)}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

function CourtRegular({ view }: { view: HillView }) {
  if (!view.regular) return null;
  return (
    <div className="mt-6 flex items-center gap-3 rounded-2xl border border-(--cc-line) bg-(--cc-card) px-4 py-3">
      <span aria-hidden className="grid size-10 flex-none place-items-center rounded-xl bg-(--cc-you) text-xl">
        📍
      </span>
      <p className="text-sm text-(--cc-muted)">
        <b className="block text-white">Court Regular</b>
        <span className="[&_a]:text-white">
          <Names players={view.regular.players} />
        </span>{" "}
        · {view.regular.games} game{view.regular.games === 1 ? "" : "s"} here in the last 30 days
      </p>
    </div>
  );
}

function firstName(name: string) {
  return name.split(" ")[0];
}

export function Names({ players }: { players: PlayerChip[] }) {
  return players.map((p, i) => (
    <span key={p.id}>
      {i > 0 && " & "}
      <PlayerName id={p.id} name={plain(p.name)} flame={false} />
    </span>
  ));
}
