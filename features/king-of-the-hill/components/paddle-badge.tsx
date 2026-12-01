// The golden paddle: a gold pickleball paddle (rounded face with an edge
// guard and a pickleball printed in the middle, short throat, wrapped grip,
// end cap). PaddleIcon is the bare shape; PaddleBadge puts it in a small
// round badge on the bottom-right of the champion's photo.
//
// The gradients use fixed ids. Every paddle on the page shares the same
// definitions, so repeating them is harmless.

export function PaddleIcon({ height, tilt = 20 }: { height: number; tilt?: number }) {
  return (
    <svg viewBox="0 0 48 92" style={{ height, transform: `rotate(${tilt}deg)` }} aria-hidden className="flex-none">
      <defs>
        <radialGradient id="cc-paddle-face" cx=".35" cy=".3" r=".85">
          <stop offset="0" stopColor="#fff0b0" />
          <stop offset=".45" stopColor="#ebbd45" />
          <stop offset="1" stopColor="#a87a1a" />
        </radialGradient>
        <linearGradient id="cc-paddle-edge" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#7a5510" />
          <stop offset=".5" stopColor="#b8861c" />
          <stop offset="1" stopColor="#6b4a0c" />
        </linearGradient>
        <linearGradient id="cc-paddle-cap" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#b8861c" />
          <stop offset=".5" stopColor="#f0c752" />
          <stop offset="1" stopColor="#8a6414" />
        </linearGradient>
      </defs>
      {/* edge guard, then the face */}
      <path d="M15 1 H33 Q47 1 47 15 V46 Q47 57 37 60 H11 Q1 57 1 46 V15 Q1 1 15 1 Z" fill="url(#cc-paddle-edge)" />
      <path
        d="M15 3.6 H33 Q44.4 3.6 44.4 15 V45.6 Q44.4 55 36.6 57.4 H11.4 Q3.6 55 3.6 45.6 V15 Q3.6 3.6 15 3.6 Z"
        fill="url(#cc-paddle-face)"
      />
      <ellipse cx="14" cy="15" rx="6" ry="10" transform="rotate(-25 14 15)" fill="#fff" opacity=".3" />
      {/* a pickleball printed on the face */}
      <circle cx="24" cy="31" r="7.5" fill="none" stroke="#8a6414" strokeOpacity=".55" strokeWidth="1.4" />
      <g fill="#8a6414" fillOpacity=".55">
        <circle cx="24" cy="27" r="1.3" />
        <circle cx="20.6" cy="31" r="1.3" />
        <circle cx="27.4" cy="31" r="1.3" />
        <circle cx="22" cy="34.8" r="1.3" />
        <circle cx="26" cy="34.8" r="1.3" />
      </g>
      {/* throat, wrapped grip, end cap */}
      <path d="M16 59 Q24 61 32 59 L29.5 67 H18.5 Z" fill="url(#cc-paddle-edge)" />
      <rect x="18.5" y="65" width="11" height="22" rx="2.5" fill="#2a2e35" />
      <g stroke="#4a4f58" strokeWidth="1.4" strokeLinecap="round">
        <path d="M19.5 70 L28.5 67.5" />
        <path d="M19.5 74.5 L28.5 72" />
        <path d="M19.5 79 L28.5 76.5" />
        <path d="M19.5 83.5 L28.5 81" />
      </g>
      <rect x="17" y="85.5" width="14" height="5.5" rx="2.75" fill="url(#cc-paddle-cap)" />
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
