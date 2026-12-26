# Together database

## Files

| File | What it does |
| --- | --- |
| `migrations/20261105180000_live_baseline.sql` | The whole database as it stood in the live project. For empty databases only. It stops with a message if Together's tables already exist. |
| `migrations/20261225190000_tighten_access.sql` | Removes three older, looser rules for profile photos and closes one internal function. Touches no table and no row. |
| `migrations/20261225200000_owner_rules.sql` | Only the sender can delete a message, within five minutes. Only the owner can delete a memory or mark it as a favourite. Touches no table and no row. |
| `migrations/20261226100000_new_features_base.sql` | Lets the app ask which newer parts this server has, and allows their kinds of notification. Changes no row. |
| `migrations/20261226100100_daily_question.sql` | The daily question: 100 questions and three new tables. The partner's answer is given out only after one's own is stored. |
| `migrations/20261226100200_important_dates.sql` | One new table for birthdays, anniversaries and other days. Both people of a pair can change it. |
| `migrations/20261226100300_thinking_of_you.sql` | One function and one index. A tap reaches only the partner, at most once in half a minute and fifty times a day. |
| `migrations/20261226100400_closed_app_notifications.sql` | One new table with the phones that want news while the app is closed. A phone asks with its own secret key and gets back only a count per kind, never a name or a text. |
| `migrations/20261226100500_voice_messages.sql` | One new column with a voice message's length, and sound files allowed in the chat's private folder. |
| `migrations/20261226100600_wish_list.sql` | One new table with the wish list. Both people of a pair can add, tick and delete. |
| `migrations/20261226110000_leave_ended_pair.sql` | After both agreed to end a pair: each person deletes their own files, leaves, and can pair again. Four functions and two rules for files. Changes no table and no row. |
| `functions/couple-storage-cleanup/` | The older way to clear an ended pair. Not switched on and not needed, see below. |
| `migrations_archive/` | Older files, kept for reading only. Never run them. |
| `tests/local/` | Tests on a throw-away database. |

Every change from now on is a new, small file. A file that has already run on the
live project is never edited.

## Testing

```bash
bash supabase/tests/local/run_local.sh
```

It needs PostgreSQL on the computer (tested with version 16) and takes a few seconds. It makes
its own temporary database, so it needs no internet and no Supabase account, and it
cannot reach the live project. Every check runs as a signed-in app user, not as the
database owner, because the owner skips Row Level Security.

The tests cover an empty project and a copy of the live project with content. In
the second one they check that no row was changed.

They do not cover the parts that Supabase itself runs: sign-in, mail, file transfer
and live updates. `server_test/` does. It runs the app's own code for two made-up
people against a whole Supabase on this computer. That needs Docker and the
[Supabase CLI](https://supabase.com/docs/guides/local-development). In
`supabase/config.toml`, for this run only, set `enable_confirmations = true` under
`[auth.email]` and raise `email_sent` and `sign_in_sign_ups` under `[auth.rate_limit]`, because the tests
open the links in the mails.

```bash
supabase start
flutter test server_test/two_people_test.dart
flutter test server_test/whole_app_test.dart \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=PRODUCTION_SUPABASE_KEY=<the publishable key that supabase start prints>
```

| File | What it checks |
| --- | --- |
| `server_test/two_people_test.dart` | Every part of the app between two phones, and that a third person gets nothing. |
| `server_test/whole_app_test.dart` | The real app from the first page to a new pair, tap by tap. |
| `server_test/cleanup_function_test.dart` | The older clean-up function. Runs only with `--dart-define=WEBHOOK_SECRET=...` while `supabase functions serve` has the same secret. |

They refuse to run against any server that is not on this computer.

## Applying to the live project

The live project was built by hand. On December 26, 2026 the ten files from
`20261225190000` to `20261226110000` were applied to it, in order. Every row that
was there before is unchanged, and the tables, rules and functions equal those of
a database built from the files here.

Its history names those ten files by the time they ran, not by the number in
their file name, and it does not name the baseline yet. So correct the history once
before the first `db push`. This changes no table and no row:

```bash
supabase link --project-ref <project-ref>
supabase migration repair --status reverted \
  20261226033207 20261226033220 20261226033221 20261226033314 20261226033519 \
  20261226033521 20261226033522 20261226033523 20261226033535 \
  20261226062402
supabase migration repair --status applied \
  20261105180000 20261225190000 20261225200000 20261226100000 20261226100100 \
  20261226100200 20261226100300 20261226100400 20261226100500 20261226100600 \
  20261226110000
```

After that, for every newer file:

```bash
supabase db push --dry-run
supabase db push
```

`--dry-run` must list only the files that are new. Make a backup before the last
command.

## What the live project does not have

Compared on December 25, 2026, before the ten files above ran. The live project
then equalled `migrations_archive/20261105160000_together_backend_baseline.sql` plus the one-hour
limit on location sharing. None of the later archived files ran there:

| Archived file | What it added | Where it is now |
| --- | --- | --- |
| `20261106040000`, `20261106040100` | five minutes to delete a message, owner-only delete of memories | `20261225200000_owner_rules.sql` |
| `20261110180000` | owner-only favourites | `20261225200000_owner_rules.sql` |
| `20261110201624` | location hidden after five minutes without an update | left out: the live limit is one hour from the start, and the app shows an old position as old |
| `20261110210000` | `get_my_pairing_info` without extra rights | left out: the function already returns only the caller's own pair |
| `20261111000000`, `20261223000000` | a column for notification settings | left out until push notifications exist, because nothing reads it |

Parts of the app that need a newer file stay hidden on a server that lacks it: the
app asks `get_server_features()` when it starts.

## Mail and links

- **New accounts:** the live project lets a new person in at once, without a mail. So
  two test accounts need no real mailbox.
- **Forgotten password:** the mail goes through Supabase's own service. It writes only
  to addresses of the project's team, a few mails an hour. For anyone else the app
  says so and points to **Settings > Change password**, which needs no mail but a phone
  that is still signed in. Mail for everyone needs your own SMTP service under
  Authentication > Emails.
- **Back to the app:** the link in a mail opens the app only when
  `together://login-callback` is on the list under Authentication > URL
  Configuration > Redirect URLs. A browser version needs its own address there too.

## Ending a pair

When both people end the pair, it gets the status `disconnecting` and everything they
shared closes at once. Then each person closes the old pair on their own phone, with a
separate tap and a clear warning. `20261226110000_leave_ended_pair.sql` does this part:

- The app deletes the files this person sent, and only those, and then calls
  `leave_ended_pair()`. From then on this person can pair again.
- What the two wrote stays closed to both until the second person leaves too. Then the
  database deletes the pair and everything in it for good.
- Neither person can delete the other's files or open them again, and an active pair
  cannot be left this way.

On a server without this file the app shows the usual pairing screen, and neither
person can pair again.

`functions/couple-storage-cleanup` is the older way and is not needed for this. Once it
is switched on, it deletes everything right after both agreed, without the separate
tap. Switch it on only if that is what you want:

1. `supabase secrets set TOGETHER_WEBHOOK_SECRET=<a long random text>`
2. `supabase functions deploy couple-storage-cleanup`
3. In the dashboard, under Database > Webhooks, add a webhook for `UPDATE` on
   `public.couples` that calls this function with the header
   `Authorization: Bearer <the same text>`.
