/* eslint-disable react/no-unescaped-entities -- marketing copy keeps its straight quotes and apostrophes */
import Image from "next/image";

// About Us: a story-style page. A centred title and mission, then pillars, photos, team and quotes.
//
// Real photos go in public/images/about/ and appear with no code changes:
//   event.jpg  "Tuesday drop-in at Fernwood"
//   team.jpg   Ben, Logan and Graeme
// Each is a CSS background layer (see .ab-img in website.css); a missing file shows the placeholder underneath.

const PILLARS = [
  {
    title: "Meet your people",
    text: "Players at your level, free when you are.",
    icon: (
      <>
        <circle cx="9" cy="8" r="3" />
        <path d="M3.5 19a5.5 5.5 0 0 1 11 0" />
        <circle cx="17" cy="9" r="2.4" />
        <path d="M15.5 14.2A4.5 4.5 0 0 1 21 18.5" />
      </>
    ),
  },
  {
    title: "Join local events",
    text: "Drop-ins, clinics, and mixers near you.",
    icon: (
      <>
        <rect x="3.5" y="5" width="17" height="15" rx="2" />
        <path d="M3.5 10h17M8 3v4M16 3v4" />
      </>
    ),
  },
  {
    title: "Safe and fair",
    text: "Matched by level. Chat first, play at public courts.",
    icon: (
      <>
        <path d="M12 3l7.5 3v5.5c0 4.6-3.2 8.2-7.5 9.5-4.3-1.3-7.5-4.9-7.5-9.5V6z" />
        <path d="m8.8 12 2.2 2.2 4.4-4.4" />
      </>
    ),
  },
];

const QUOTES = [
  {
    quote: "Bink made it effortless to find competition to improve my game, or a partner to complement it.",
    name: "Theo Young",
    detail: "Semi-pro player",
    img: { src: "/images/theo-young.jpg", w: 386, h: 518 },
  },
  {
    quote: "I met Johahn on Bink. Since then we've become a doubles duo that wins tournaments at the 4.5 level.",
    name: "Alex and Johahn",
    detail: "Doubles partners",
    img: { src: "/images/alex-and-johahn.jpg", w: 900, h: 675 },
  },
];

export function About() {
  return (
    <div className="ab">
      {/* 1–2. Title and mission, centred */}
      <div className="ab-intro">
        <p className="ab-label">About us</p>
        <h2>Why we started</h2>
        <div className="ab-mission">
          <p>
            Pickleball is the fastest-growing sport in North America, and Victoria is no different. New players pick up a
            paddle every week, but finding people at your level, on your schedule, still comes down to luck, group chats,
            and showing up hoping for a&nbsp;game.
          </p>
          <p>
            We're three local players who built Bink to change that. Bink matches you with players who fit your game,
            makes it easy to join drop-ins, clinics, and mixers near you, and helps you turn one game into a regular crew.
            Our goal is simple: grow the sport in Victoria and make sure no one has to play&nbsp;alone.
          </p>
        </div>
      </div>

      {/* 3. Pillars */}
      <div className="ab-pillars">
        {PILLARS.map((p) => (
          <div key={p.title}>
            <span className="ab-icon" aria-hidden="true">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round">
                {p.icon}
              </svg>
            </span>
            <h3>{p.title}</h3>
            <p>{p.text}</p>
          </div>
        ))}
      </div>

      {/* 4. Event photo */}
      <div className="ab-photo ab-wide ab-event">
        <span className="ab-ph" aria-hidden="true">Event photo</span>
        <div className="ab-img" role="img" aria-label="Players at a Tuesday drop-in at Fernwood" />
        <p className="ab-cap">Tuesday drop-in at Fernwood</p>
      </div>

      {/* 5. Who we are */}
      <div>
        <p className="ab-label">Who we are</p>
        <div className="ab-photo ab-wide ab-team">
          <span className="ab-ph" aria-hidden="true">Group photo</span>
          <div className="ab-img" role="img" aria-label="Ben, Logan and Graeme" />
          <p className="ab-cap">Ben, Logan and Graeme · Victoria players and Bink co-founders</p>
        </div>
      </div>

      {/* 6. Quotes */}
      <div>
        <p className="ab-label">From our players</p>
        <div className="ab-quotes">
          {QUOTES.map((q) => (
            <div className="ab-q" key={q.name}>
              <span className="ab-mark" aria-hidden="true">
                “
              </span>
              <blockquote>{q.quote}</blockquote>
              <div className="ab-who">
                <Image src={q.img.src} alt="" width={q.img.w} height={q.img.h} sizes="44px" />
                <span>
                  <b>{q.name}</b>
                  {q.detail}
                </span>
              </div>
            </div>
          ))}
        </div>
      </div>

      {/* 7. End */}
      <div className="ctas">
        <a className="btn" href="#events">
          See local events
        </a>
        <a className="btn ghost" href="#faq">
          Read the FAQ
        </a>
      </div>
    </div>
  );
}
