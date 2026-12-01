// Phone mockup for the Find Players section: one "Best matches" profile card from the app.
// Follows docs/superpowers/specs/2026-11-24-matchmaking-design.md: no score numbers shown
// (the spec's anti-goal), joining is by request ("Ask to play"), players are 18+,
// and activity is "last active", not how often someone plays. Sample data only.

export function MatchPhone() {
  return (
    <div className="mp" role="img" aria-label="Preview of the Bink app: a best-match player card with an Ask to play button">
      <div className="mp-screen">
        <span className="mp-notch" />
        <div className="mp-top">
          <b>Best matches</b>
          <span>
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <path d="M12 21s-7-6.2-7-11.5a7 7 0 0 1 14 0C19 14.8 12 21 12 21z" />
              <circle cx="12" cy="9.5" r="2.5" />
            </svg>
            Victoria
          </span>
        </div>

        <div className="mp-card">
          <div className="mp-photo">
            <span className="mp-badge">Top match</span>
            <span className="mp-initial">M</span>
            <div className="mp-id">
              <b>Maya, 34</b>
              <span>3.5 · Doubles · Competitive</span>
            </div>
          </div>
          <div className="mp-body">
            <div className="mp-chips">
              <span>Tue + Thu evenings</span>
              <span>Fernwood, Oak Bay</span>
              <span>Active this week</span>
            </div>
            <p className="mp-why">Same level, same nights, 2&nbsp;courts in&nbsp;common.</p>
            <span className="mp-ask">Ask to play</span>
          </div>
        </div>
      </div>
    </div>
  );
}
