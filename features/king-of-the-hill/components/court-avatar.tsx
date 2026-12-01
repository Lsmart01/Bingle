// A player's avatar on the Champion of the Court screen. Players don't have
// photos yet, so it shows their initials on one neutral colour, with a gold
// ring and the paddle badge for the champion.
import { PaddleBadge } from "./paddle-badge";

type Props = { name: string; size: number; champion?: boolean };

function initials(name: string) {
  const words = name.replace(/\(.*?\)/g, "").trim().split(/\s+/).filter(Boolean);
  return ((words[0]?.[0] ?? "") + (words[1]?.[0] ?? "")).toUpperCase() || "?";
}

export function CourtAvatar({ name, size, champion = false }: Props) {
  return (
    <span className="relative inline-block flex-none" style={{ width: size, height: size }}>
      <span
        aria-hidden
        className="grid size-full place-items-center rounded-full bg-(--cc-avatar) font-bold text-white"
        style={{
          fontSize: size * 0.36,
          boxShadow: champion ? `0 0 0 ${size >= 48 ? 3 : 2}px var(--cc-gold)` : undefined,
        }}
      >
        {initials(name)}
      </span>
      {champion && <PaddleBadge size={Math.max(16, Math.round(size * 0.38))} />}
    </span>
  );
}
