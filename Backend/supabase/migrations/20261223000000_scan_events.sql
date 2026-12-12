-- Card scan analytics (PRD v1.4 addendum K1): scans are free and unlimited,
-- recognised on the phone; these count how often people scan, how often a
-- card is matched, and how often a scanned card is added.
create or replace function public.analytics_event_names()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array[
    'onboarding_completed', 'binder_created', 'page_created', 'page_published',
    'card_searched', 'card_pages_viewed', 'feed_viewed', 'feed_page_impression',
    'page_liked', 'page_saved', 'slot_marked_owned', 'wishlist_viewed',
    'master_set_created', 'paywall_viewed', 'subscription_started', 'subscription_restored',
    'report_submitted', 'user_blocked', 'cost_to_complete_viewed', 'app_opened',
    'scan_started', 'scan_matched', 'scan_added'
  ];
$$;
