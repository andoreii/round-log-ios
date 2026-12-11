-- Initial schema.
-- Ids are generated on the phone. updated_at is the phone's edit time (newest edit wins);
-- server_updated_at is set here on every write and is the pull cursor.

-- Profile ------------------------------------------------------------------

create table public.profiles (
  id                uuid primary key references auth.users on delete cascade,
  name              text not null default '',
  handicap          numeric(3,1),
  photo_crop_scale  real,
  photo_crop_x      real,
  photo_crop_y      real,
  has_photo         boolean not null default false,
  updated_at        timestamptz not null default now()
);

-- Courses ------------------------------------------------------------------

create table public.courses (
  id                 uuid primary key,
  user_id            uuid not null default auth.uid() references auth.users on delete cascade,
  name               text not null check (length(name) between 1 and 100),
  place              text not null default '',
  hole_count         smallint not null check (hole_count in (9, 18)),
  position           int not null default 0,
  has_poster         boolean not null default false,
  created_at         timestamptz not null,
  updated_at         timestamptz not null,
  deleted_at         timestamptz,
  server_updated_at  timestamptz not null default now()
);

create table public.course_tees (
  course_id  uuid not null references public.courses on delete cascade,
  name       text not null check (length(name) between 1 and 30),
  position   smallint not null,
  primary key (course_id, name)
);

create table public.course_holes (
  course_id  uuid not null references public.courses on delete cascade,
  number     smallint not null check (number between 1 and 18),
  par        smallint not null check (par between 3 and 6),
  handicap   smallint check (handicap between 1 and 18),
  primary key (course_id, number)
);

create table public.course_hole_yards (
  course_id  uuid not null,
  tee        text not null,
  number     smallint not null,
  yards      smallint not null check (yards > 0),
  primary key (course_id, tee, number),
  foreign key (course_id, tee)    references public.course_tees  on delete cascade on update cascade,
  foreign key (course_id, number) references public.course_holes on delete cascade
);

-- Rounds -------------------------------------------------------------------

create table public.rounds (
  id                 uuid primary key,
  user_id            uuid not null default auth.uid() references auth.users on delete cascade,
  course_id          uuid not null references public.courses on delete cascade,
  played_at          timestamptz not null,
  tees               text not null,  -- copied, so renaming a course's tee doesn't rewrite past rounds
  holes_played       text not null check (holes_played in ('eighteen', 'front9', 'back9')),
  mode               text not null check (mode in ('zen', 'deep')),
  round_type         text not null check (round_type in ('casual', 'competitive', 'tournament', 'practice')),
  notes              text not null default '',
  updated_at         timestamptz not null,
  deleted_at         timestamptz,
  server_updated_at  timestamptz not null default now()
);

create table public.round_conditions (
  round_id   uuid not null references public.rounds on delete cascade,
  condition  text not null check (condition in ('sunny', 'cloudy', 'windy', 'rain', 'hot', 'cold')),
  primary key (round_id, condition)
);

-- One row per hole actually played. par is the par at the time of play.
create table public.round_holes (
  round_id         uuid not null references public.rounds on delete cascade,
  number           smallint not null check (number between 1 and 18),
  par              smallint not null check (par between 3 and 6),
  strokes          smallint check (strokes between 1 and 20),
  putts            smallint check (putts between 0 and 10),
  tee_x            real check (tee_x between -1 and 1),
  tee_y            real check (tee_y between -1 and 1),
  tee_label        text,
  tee_penalty      text check (tee_penalty in ('ob', 'hazard', 'bunker')),
  approach_x       real check (approach_x between -1 and 1),
  approach_y       real check (approach_y between -1 and 1),
  approach_label   text,
  approach_yards   smallint check (approach_yards > 0),
  penalty_strokes  smallint not null default 0 check (penalty_strokes between 0 and 9),
  primary key (round_id, number)
);

create table public.round_hole_penalties (
  round_id  uuid not null,
  number    smallint not null,
  type      text not null check (type in ('ob', 'water', 'unplayable', 'lostBall')),
  primary key (round_id, number, type),
  foreign key (round_id, number) references public.round_holes on delete cascade
);

create index on public.courses (user_id, server_updated_at);
create index on public.rounds  (user_id, server_updated_at);
create index on public.rounds  (user_id, played_at desc) where deleted_at is null;
create index on public.rounds  (course_id);

-- server_updated_at ---------------------------------------------------------

create function public.touch_server_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.server_updated_at := now();
  return new;
end $$;

create trigger courses_touch before insert or update on public.courses
  for each row execute function public.touch_server_updated_at();
create trigger rounds_touch before insert or update on public.rounds
  for each row execute function public.touch_server_updated_at();

-- Row-level security ---------------------------------------------------------

alter table public.profiles             enable row level security;
alter table public.courses              enable row level security;
alter table public.course_tees          enable row level security;
alter table public.course_holes         enable row level security;
alter table public.course_hole_yards    enable row level security;
alter table public.rounds               enable row level security;
alter table public.round_conditions     enable row level security;
alter table public.round_holes          enable row level security;
alter table public.round_hole_penalties enable row level security;

create policy own on public.profiles for all to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy own on public.courses for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- A round may only point at one of the user's own courses (foreign keys skip RLS).
create policy own on public.rounds for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid())
    and exists (select 1 from public.courses c where c.id = course_id and c.user_id = (select auth.uid())));

create policy own on public.course_tees for all to authenticated
  using (exists (select 1 from public.courses c where c.id = course_id and c.user_id = (select auth.uid())))
  with check (exists (select 1 from public.courses c where c.id = course_id and c.user_id = (select auth.uid())));
create policy own on public.course_holes for all to authenticated
  using (exists (select 1 from public.courses c where c.id = course_id and c.user_id = (select auth.uid())))
  with check (exists (select 1 from public.courses c where c.id = course_id and c.user_id = (select auth.uid())));
create policy own on public.course_hole_yards for all to authenticated
  using (exists (select 1 from public.courses c where c.id = course_id and c.user_id = (select auth.uid())))
  with check (exists (select 1 from public.courses c where c.id = course_id and c.user_id = (select auth.uid())));

create policy own on public.round_conditions for all to authenticated
  using (exists (select 1 from public.rounds r where r.id = round_id and r.user_id = (select auth.uid())))
  with check (exists (select 1 from public.rounds r where r.id = round_id and r.user_id = (select auth.uid())));
create policy own on public.round_holes for all to authenticated
  using (exists (select 1 from public.rounds r where r.id = round_id and r.user_id = (select auth.uid())))
  with check (exists (select 1 from public.rounds r where r.id = round_id and r.user_id = (select auth.uid())));
create policy own on public.round_hole_penalties for all to authenticated
  using (exists (select 1 from public.rounds r where r.id = round_id and r.user_id = (select auth.uid())))
  with check (exists (select 1 from public.rounds r where r.id = round_id and r.user_id = (select auth.uid())));

-- Signed-in users only; anon gets nothing.
revoke all on all tables in schema public from anon;
grant select, insert, update, delete on all tables in schema public to authenticated;

-- Save functions: one transaction per course or round, newest edit wins ------

-- Payload: { id, name, place, hole_count, position, has_poster, created_at, updated_at, deleted_at,
--            tees: [{name, position}], holes: [{number, par, handicap}], yards: [{tee, number, yards}] }
-- Returns the stored server_updated_at (unchanged if the incoming edit was older).
create function public.save_course(course jsonb) returns timestamptz
language plpgsql security invoker set search_path = '' as $$
declare
  cid uuid := (course->>'id')::uuid;
  incoming timestamptz := (course->>'updated_at')::timestamptz;
  stored public.courses%rowtype;
  result timestamptz;
begin
  select * into stored from public.courses where id = cid;
  if found and stored.updated_at >= incoming then
    return stored.server_updated_at;
  end if;

  insert into public.courses (id, name, place, hole_count, position, has_poster, created_at, updated_at, deleted_at)
  values (cid, course->>'name', coalesce(course->>'place', ''), (course->>'hole_count')::smallint,
          coalesce((course->>'position')::int, 0), coalesce((course->>'has_poster')::boolean, false),
          (course->>'created_at')::timestamptz, incoming, (course->>'deleted_at')::timestamptz)
  on conflict (id) do update set
    name = excluded.name, place = excluded.place, hole_count = excluded.hole_count,
    position = excluded.position, has_poster = excluded.has_poster,
    updated_at = excluded.updated_at, deleted_at = excluded.deleted_at
  returning server_updated_at into result;

  -- Replace children (yards go with their tees and holes).
  delete from public.course_tees  where course_id = cid;
  delete from public.course_holes where course_id = cid;
  insert into public.course_tees (course_id, name, position)
    select cid, t.name, t.position from jsonb_to_recordset(course->'tees') as t(name text, position smallint);
  insert into public.course_holes (course_id, number, par, handicap)
    select cid, h.number, h.par, h.handicap from jsonb_to_recordset(course->'holes') as h(number smallint, par smallint, handicap smallint);
  insert into public.course_hole_yards (course_id, tee, number, yards)
    select cid, y.tee, y.number, y.yards from jsonb_to_recordset(course->'yards') as y(tee text, number smallint, yards smallint);

  return result;
end $$;

-- Payload: { id, course_id, played_at, tees, holes_played, mode, round_type, notes, updated_at, deleted_at,
--            conditions: ["sunny", ...],
--            holes: [{number, par, strokes, putts, tee_x, tee_y, tee_label, tee_penalty,
--                     approach_x, approach_y, approach_label, approach_yards, penalty_strokes,
--                     penalty_types: ["ob", ...]}] }
create function public.save_round(round jsonb) returns timestamptz
language plpgsql security invoker set search_path = '' as $$
declare
  rid uuid := (round->>'id')::uuid;
  incoming timestamptz := (round->>'updated_at')::timestamptz;
  stored public.rounds%rowtype;
  result timestamptz;
begin
  select * into stored from public.rounds where id = rid;
  if found and stored.updated_at >= incoming then
    return stored.server_updated_at;
  end if;

  insert into public.rounds (id, course_id, played_at, tees, holes_played, mode, round_type, notes, updated_at, deleted_at)
  values (rid, (round->>'course_id')::uuid, (round->>'played_at')::timestamptz, round->>'tees',
          round->>'holes_played', round->>'mode', round->>'round_type', coalesce(round->>'notes', ''),
          incoming, (round->>'deleted_at')::timestamptz)
  on conflict (id) do update set
    course_id = excluded.course_id, played_at = excluded.played_at, tees = excluded.tees,
    holes_played = excluded.holes_played, mode = excluded.mode, round_type = excluded.round_type,
    notes = excluded.notes, updated_at = excluded.updated_at, deleted_at = excluded.deleted_at
  returning server_updated_at into result;

  -- Replace children (penalties go with their holes).
  delete from public.round_conditions where round_id = rid;
  delete from public.round_holes      where round_id = rid;
  insert into public.round_conditions (round_id, condition)
    select rid, c from jsonb_array_elements_text(round->'conditions') as c;
  insert into public.round_holes (round_id, number, par, strokes, putts, tee_x, tee_y, tee_label, tee_penalty,
                                  approach_x, approach_y, approach_label, approach_yards, penalty_strokes)
    select rid, h.number, h.par, h.strokes, h.putts, h.tee_x, h.tee_y, h.tee_label, h.tee_penalty,
           h.approach_x, h.approach_y, h.approach_label, h.approach_yards, coalesce(h.penalty_strokes, 0)
    from jsonb_to_recordset(round->'holes') as h(number smallint, par smallint, strokes smallint, putts smallint,
         tee_x real, tee_y real, tee_label text, tee_penalty text, approach_x real, approach_y real,
         approach_label text, approach_yards smallint, penalty_strokes smallint);
  insert into public.round_hole_penalties (round_id, number, type)
    select rid, (h->>'number')::smallint, p
    from jsonb_array_elements(round->'holes') as h, jsonb_array_elements_text(h->'penalty_types') as p;

  return result;
end $$;

revoke execute on function public.save_course(jsonb), public.save_round(jsonb) from public, anon;
grant  execute on function public.save_course(jsonb), public.save_round(jsonb) to authenticated;

-- Storage ---------------------------------------------------------------------
-- posters/{user_id}/{course_id}.jpg, avatars/{user_id}/avatar.jpg and original.jpg

insert into storage.buckets (id, name, public)
values ('posters', 'posters', false), ('avatars', 'avatars', false)
on conflict (id) do nothing;

create policy "own folder" on storage.objects for all to authenticated
  using (bucket_id in ('posters', 'avatars') and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id in ('posters', 'avatars') and (storage.foldername(name))[1] = (select auth.uid())::text);
