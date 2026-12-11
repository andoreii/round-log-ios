begin;

insert into auth.users (id, aud, role, email) values
  ('00000000-0000-0000-0000-00000000000a', 'authenticated', 'authenticated', 'a@test.invalid'),
  ('00000000-0000-0000-0000-00000000000b', 'authenticated', 'authenticated', 'b@test.invalid');

set local role authenticated;

do $$
declare n int; t text;
begin
  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);

  perform public.save_course('{"id":"11111111-1111-1111-1111-111111111111","name":"Test Course","place":"Testville","hole_count":9,
    "created_at":"2026-12-01T00:00:00Z","updated_at":"2026-12-01T00:00:00Z",
    "tees":[{"name":"White","position":0}],
    "holes":[{"number":1,"par":4,"handicap":7},{"number":2,"par":3}],
    "yards":[{"tee":"White","number":1,"yards":385}]}');

  perform public.save_round('{"id":"22222222-2222-2222-2222-222222222222","course_id":"11111111-1111-1111-1111-111111111111",
    "played_at":"2026-12-02T00:00:00Z","tees":"White","holes_played":"eighteen","mode":"deep","round_type":"casual",
    "notes":"new","updated_at":"2026-12-02T10:00:00Z","conditions":["sunny","windy"],
    "holes":[{"number":1,"par":4,"strokes":5,"putts":2,"tee_x":0.1,"tee_y":0.2,"tee_label":"Fairway",
              "penalty_strokes":1,"penalty_types":["ob","water"]},
             {"number":2,"par":3,"strokes":3}]}');

  select count(*) into n from public.course_hole_yards;    assert n = 1, 'yards: ' || n;
  select count(*) into n from public.round_conditions;     assert n = 2, 'conditions: ' || n;
  select count(*) into n from public.round_holes;          assert n = 2, 'holes: ' || n;
  select count(*) into n from public.round_hole_penalties; assert n = 2, 'penalties: ' || n;

  perform public.save_round('{"id":"22222222-2222-2222-2222-222222222222","course_id":"11111111-1111-1111-1111-111111111111",
    "played_at":"2026-12-02T00:00:00Z","tees":"White","holes_played":"eighteen","mode":"deep","round_type":"casual",
    "notes":"old","updated_at":"2026-12-02T09:00:00Z","conditions":[],"holes":[]}');
  select notes into t from public.rounds;                  assert t = 'new', 'older edit won: ' || t;
  select count(*) into n from public.round_holes;          assert n = 2, 'older edit touched holes: ' || n;

  perform public.save_round('{"id":"22222222-2222-2222-2222-222222222222","course_id":"11111111-1111-1111-1111-111111111111",
    "played_at":"2026-12-02T00:00:00Z","tees":"White","holes_played":"front9","mode":"deep","round_type":"casual",
    "notes":"edited","updated_at":"2026-12-02T11:00:00Z","conditions":["rain"],
    "holes":[{"number":1,"par":4,"strokes":4}]}');
  select notes into t from public.rounds;                  assert t = 'edited', 'newer edit lost: ' || t;
  select count(*) into n from public.round_holes;          assert n = 1, 'holes not replaced: ' || n;
  select count(*) into n from public.round_hole_penalties; assert n = 0, 'penalties not replaced: ' || n;

  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000b","role":"authenticated"}', true);
  select count(*) into n from public.courses;              assert n = 0, 'B sees courses';
  select count(*) into n from public.rounds;               assert n = 0, 'B sees rounds';
  select count(*) into n from public.round_holes;          assert n = 0, 'B sees holes';
  select count(*) into n from public.course_holes;         assert n = 0, 'B sees course holes';

  begin
    perform public.save_round('{"id":"33333333-3333-3333-3333-333333333333","course_id":"11111111-1111-1111-1111-111111111111",
      "played_at":"2026-12-03T00:00:00Z","tees":"White","holes_played":"eighteen","mode":"zen","round_type":"casual",
      "updated_at":"2026-12-03T00:00:00Z","conditions":[],"holes":[]}');
    raise exception 'B attached a round to A''s course';
  exception when insufficient_privilege then null;
  end;

  begin
    perform public.save_course('{"id":"11111111-1111-1111-1111-111111111111","name":"Hijacked","hole_count":18,
      "created_at":"2026-12-05T00:00:00Z","updated_at":"2026-12-05T00:00:00Z","tees":[],"holes":[],"yards":[]}');
    raise exception 'B overwrote A''s course';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
  perform public.save_course('{"id":"11111111-1111-1111-1111-111111111111","name":"Test Course","hole_count":9,
    "created_at":"2026-12-01T00:00:00Z","updated_at":"2026-12-04T00:00:00Z","deleted_at":"2026-12-04T00:00:00Z",
    "tees":[],"holes":[],"yards":[]}');
  select count(*) into n from public.rounds where deleted_at is not null; assert n = 1, 'course tombstone left its round';
end $$;

select 'ok' as result;
rollback;
