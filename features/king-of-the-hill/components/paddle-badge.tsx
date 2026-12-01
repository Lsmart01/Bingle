// The golden paddle: the approved pickleball paddle shape (wide rounded face,
// edge guard, short throat, wrapped grip, end cap). PaddleIcon is the bare
// shape; PaddleBadge puts it in a small round badge on the bottom-right of
// the champion's photo.

export function PaddleIcon({ height, tilt = 20 }: { height: number; tilt?: number }) {
  return (
    <svg viewBox="0 0 48 92" style={{ height, transform: `rotate(${tilt}deg)` }} aria-hidden className="flex-none">
      <path d="M8 1 H40 Q47 1 47 8 V44 Q47 52 41 55 L30 60 H18 L7 55 Q1 52 1 44 V8 Q1 1 8 1 Z" fill="#a87f1f" />
      <path d="M9 4 H39 Q44 4 44 9 V43 Q44 49 39 52 L29 56.5 H19 L9 52 Q4 49 4 43 V9 Q4 4 9 4 Z" fill="#e5b53e" />
      <path d="M10 8 H22 Q12 18 9 34 V12 Q9 8 10 8 Z" fill="#fff" opacity=".35" />
      <path d="M18 56 H30 L29 62 H19 Z" fill="#a87f1f" />
      <rect x="18.5" y="61" width="11" height="26" rx="2.5" fill="#2a2e35" />
      <rect x="17.5" y="86" width="13" height="5" rx="2.5" fill="#e5b53e" />
    </svg>
  );
}

export function PaddleBadge({ size }: { size: number }) {
  return (
    <span
      role="img"
      aria-label="Holds the paddle"
      className="absolute grid place-items-center rounded-full bg-(--cc-bg) ring-2 ring-(--cc-gold)"
      style={{ width: size, height: size, right: -size * 0.25, bottom: -size * 0.15 }}
    >
      <PaddleIcon height={size * 0.72} />
    </span>
  );
}
