-- Medicine search also matches ingredients ("Paracetamol 650" finds Dolo 650, Calpol...).
-- Run in the Supabase SQL editor after 0001_init.sql. Safe to run again (it replaces the functions).
--
-- Score per product = the better of
--   name match:        similarity(name, text)
--   ingredient match:  word_similarity(text, composition) x 0.85
-- word_similarity finds the text inside a longer composition such as
-- "Ibuprofen (400mg) + Paracetamol (325mg)". The 0.85 weight keeps an exact brand-name
-- match above products that only share the ingredient. Both conditions use the trigram
-- indexes on name and composition.

-- Return columns change (matched_on added), so the old versions are dropped first.
drop function if exists public.search_medicines(text, int);
drop function if exists public.match_medicines(text[], int);

create function public.match_medicines(candidates text[], p_limit int default 5)
returns table (id bigint, name text, composition text, manufacturer text, pack_size text, type text,
               uses text, side_effects text, score real, matched text, matched_on text)
language sql stable as $$
  select m.id, m.name, m.composition, m.manufacturer, m.pack_size, m.type, m.uses, m.side_effects,
         greatest(x.name_score, x.ingredient_score)::real as score,
         x.matched,
         -- 'name' if the brand name matched any of the text lines, even when an ingredient line scored higher.
         case when x.name_hit then 'name' else 'ingredient' end as matched_on
  from (
    select m.id,
           max(case when m.name % c then similarity(m.name, c) else 0 end) as name_score,
           max(case when c <% m.composition then word_similarity(c, m.composition) * 0.85 else 0 end) as ingredient_score,
           bool_or(m.name % c) as name_hit,
           (array_agg(c order by greatest(similarity(m.name, c),
                                          coalesce(word_similarity(c, m.composition), 0) * 0.85) desc))[1] as matched
    from unnest(candidates[1:10]) as c
    join public.medicine_catalog m on (m.name % c or c <% m.composition)
    group by m.id
  ) x
  join public.medicine_catalog m on m.id = x.id
  order by score desc, m.name
  limit least(p_limit, 20);
$$;

-- What the user types: same scoring, one query string.
create function public.search_medicines(q text, p_limit int default 10)
returns table (id bigint, name text, composition text, manufacturer text, pack_size text, type text,
               uses text, side_effects text, score real, matched text, matched_on text)
language sql stable as $$
  select * from public.match_medicines(array[q], p_limit);
$$;

grant execute on function public.match_medicines(text[], int) to authenticated;
grant execute on function public.search_medicines(text, int) to authenticated;
