-- Deleting a course on the phone deletes its rounds too. The phone only queues the course tombstone,
-- so the server marks the rounds deleted in the same transaction, and other devices pull them as deletions.

create or replace function public.save_course(course jsonb) returns timestamptz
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

  if (course->>'deleted_at') is not null then
    update public.rounds
       set deleted_at = (course->>'deleted_at')::timestamptz, updated_at = greatest(updated_at, incoming)
     where course_id = cid and deleted_at is null;
  end if;

  return result;
end $$;
