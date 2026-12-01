// A player's avatar on the Champion of the Court screen: their photo if they
// have one, otherwise their initials on one neutral colour. The champion gets
// a gold ring and the paddle badge.
import { PaddleBadge } from "./paddle-badge";

type Props = { name: string; size: number; photoUrl?: string; champion?: boolean };

function initials(name: string) {
  const words = name.replace(/\(.*?\)/g, "").trim().split(/\s+/).filter(Boolean);
  return ((words[0]?.[0] ?? "") + (words[1]?.[0] ?? "")).toUpperCase() || "?";
}

export function CourtAvatar({ name, size, photoUrl, champion = false }: Props) {
  return (
    <span className="relative inline-block flex-none" style={{ width: size, height: size }}>
      <span
        aria-hidden
        className="grid size-full place-items-center rounded-full bg-(--cc-avatar) font-bold text-white"
        style={{
          fontSize: size * 0.36,
          boxShadow: champion ? `0 0 0 ${size >= 48 ? 3 : 2}px var(--cc-gold)` : undefined,
          // Zoomed towards the face, which sits near the top of most portrait photos.
          ...(photoUrl ? { backgroundImage: `url(${photoUrl})`, backgroundSize: "260%", backgroundPosition: "56% 10%" } : {}),
        }}
      >
        {!photoUrl && initials(name)}
      </span>
      {champion && <PaddleBadge size={Math.max(16, Math.round(size * 0.38))} />}
    </span>
  );
}
