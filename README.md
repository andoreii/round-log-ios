# round-log

A golf round tracker I built for my iPhone. I wanted to log rounds hole by hole between shots, and see how I'm actually playing over time.

## Screenshots

_Coming soon._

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

## License

MIT
