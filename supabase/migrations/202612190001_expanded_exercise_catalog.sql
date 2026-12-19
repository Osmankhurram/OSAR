-- Expand the accepted IDs without relabeling history or changing account access.
begin;
alter table public.training_results
  drop constraint training_results_technique_id_check;
alter table public.training_results
  add constraint training_results_technique_id_check
  check (technique_id in (
    'jab', 'cross', 'hook', 'one-two', 'one-two-hook', 'slip-cross',
    'weight-shift', 'side-step', 'mini-squat', 'heel-raise', 'march', 'arm-raise',
    'seated-march', 'knee-extension', 'sit-to-stand', 'seated-side-bend', 'seated-reach', 'seated-row',
    'bicep-curl', 'front-raise', 'shoulder-shrug', 'side-leg-raise', 'hamstring-curl',
    'side-tap', 'forward-tap', 'supported-knee-lift'
  ));
commit;
