# Phase 0: sign-in and per-user data

Run these yourself in the Supabase SQL editor, in this order. Each script is one
transaction: if anything fails, nothing changes.

1. **Back up.** Run `01_backup.sql`. Also download every table as CSV from the
   Table Editor and keep the files outside GitHub.
2. **Create your login.** In Authentication, turn off "Allow new users to sign
   up". Then go to Authentication -> Users -> Add user, enter your email and
   password, and turn on Auto Confirm. Copy your User UID.
3. **Add owners.** Open `02_add_user_id.sql` in the editor, replace the two
   placeholders (your User UID, the first 8 characters of your sync code), and
   run it. The old app keeps working. In the final table, `under_code` and
   `owned` should match on every line.
4. **Deploy the new app.** Merge the pull request. Sign in on the laptop and in
   the iPhone Home Screen app (Safari and the Home Screen app need separate
   sign-ins). Check that your cards load, that an answer is still saved after a
   reload, and that the streak goes up. Don't use the old app from here on.
5. **Lock down.** Run `03_lockdown.sql` with the same two values.
   `still_unowned` should be 0 on every line.
6. **If something is wrong after step 5,** run `04_rollback_lockdown.sql`. The
   old app works again, and you can run step 5 again later.

Never commit the filled-in UID or sync code.
