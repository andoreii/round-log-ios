# round-log

A golf round tracker I built for my iPhone. I wanted to log rounds hole by hole between shots, and see how I'm actually playing over time.

## Screenshots

### Home, History, Trends

<p>
  <img src="docs/screenshots/home.png" width="250" alt="Home">
  <img src="docs/screenshots/history.png" width="250" alt="History">
  <img src="docs/screenshots/trends.png" width="250" alt="Trends">
</p>

### Playing a round

<p>
  <img src="docs/screenshots/round-deep.png" width="250" alt="Deep mode hole">
  <img src="docs/screenshots/sheet-tee.png" width="250" alt="Tee shot sheet">
  <img src="docs/screenshots/sheet-yards.png" width="250" alt="Approach distance sheet">
</p>
<p>
  <img src="docs/screenshots/sheet-approach.png" width="250" alt="Approach sheet">
  <img src="docs/screenshots/sheet-penalties.png" width="250" alt="Penalties sheet">
  <img src="docs/screenshots/summary.png" width="250" alt="Round summary">
</p>

## What it does

- Log each hole as a short sentence you tap to edit. Zen mode records strokes only; Deep mode adds putts, tee shot, approach and penalties.
- Set up your own courses, with par, stroke index and yardage per tee.
- Leave a round and pick it up later.
- See every round in History, and trends over your last 5, 10 or 20 rounds.
- Works offline and syncs when there's a connection.

## Built with

SwiftUI and SwiftData (iOS 17+, Liquid Glass on iOS 26), with Supabase for sign-in, sync and storage.

## How it works

Everything saves on the phone first. Changes wait in an outbox and sync to Supabase when there's a connection, and the newest edit wins. On the server, row-level security keeps each account's data private.

<img src="docs/schema.svg" alt="Database schema">

## License

MIT
