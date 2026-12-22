-- AWS move: my_profile() must be able to write.
--
-- It is the app's first call after signing in. PostgREST runs a function
-- marked stable in a read-only transaction, where the auth.ensure_user() hook
-- (Backend/postgres/platform.sql) can't add the new person's row, so on AWS a
-- first sign-in would load no profile. Volatile gives the call a read-write
-- transaction. On Supabase, which makes the row at sign-up, nothing changes.
alter function public.my_profile() volatile;
