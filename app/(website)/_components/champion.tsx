/* eslint-disable react/no-unescaped-entities -- marketing copy keeps its straight quotes and apostrophes */
"use client";

import { useEffect, useRef, useState } from "react";

// Champion of the Court, shown inside the Find Players view.
// A dark panel: the pitch on the left, a preview of the app's champion card on the right.
// The card uses sample data (Jordan Lee is one of the sample players in design/champion-of-the-court.html).

function Crown() {
  return (
    <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
      <path d="M3 7.5l4.6 4.1L12 4.5l4.4 7.1L21 7.5 19.2 18H4.8L3 7.5z" />
      <rect x="4.8" y="19.2" width="14.4" height="1.8" rx=".6" />
    </svg>
  );
}

export function Champion() {
  const ref = useRef<HTMLDivElement>(null);
  const [shown, setShown] = useState(false);

  // Fade up once, the first time the panel scrolls into view.
  // With reduce motion on, the CSS never hides it, so it just appears.
  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    const io = new IntersectionObserver(
      (entries) => {
        if (entries.some((e) => e.isIntersecting)) {
          setShown(true);
          io.disconnect();
        }
      },
      { threshold: 0.2 },
    );
    io.observe(el);
    return () => io.disconnect();
  }, []);

  return (
    <div ref={ref} className={shown ? "cc in" : "cc"}>
      <div className="cc-txt">
        <p className="cc-label">
          <Crown />
          Champion of the Court
        </p>
        <h2>Win your court</h2>
        <p className="cc-lead">Win the most games at your court in 30 days, and you're the&nbsp;champ.</p>
        <ol className="cc-steps">
          <li>Play anyone at your court.</li>
          <li>Log the score. It counts once your opponent confirms, or after 24 hours.</li>
          <li>The player with the most wins in 30 days takes the crown.</li>
        </ol>
      </div>

      <div className="cc-card" role="group" aria-label="Example champion card">
        <div className="cc-who">
          <span className="cc-av" aria-hidden="true">
            J
            <span className="cc-badge">
              <Crown />
            </span>
          </span>
          <div>
            <span className="cc-title">Champion of Fernwood</span>
            <span className="cc-name">Jordan Lee</span>
          </div>
        </div>
        <dl className="cc-stats">
          <div>
            <dt>Days as champ</dt>
            <dd>9</dd>
          </div>
          <div>
            <dt>Record</dt>
            <dd>7–2</dd>
          </div>
          <div>
            <dt>In a row</dt>
            <dd>3</dd>
          </div>
        </dl>
      </div>
    </div>
  );
}
