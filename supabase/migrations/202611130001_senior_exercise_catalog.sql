-- Expand content IDs without rewriting existing training history or changing RLS.
-- Keep legacy IDs so existing accounts and older clients can still sync their results.
begin;
alter table public.training_results
  drop constraint training_results_technique_id_check;
alter table public.training_results
  add constraint training_results_technique_id_check
  check (technique_id in (
    'jab', 'cross', 'hook', 'one-two', 'one-two-hook', 'slip-cross',
    'weight-shift', 'side-step', 'mini-squat', 'heel-raise', 'march', 'arm-raise'
  ));
commit;
