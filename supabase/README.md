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
| `functions/couple-storage-cleanup/` | Deletes a pair's files and then the pair, after both people agreed to end it. Not switched on yet, see below. |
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

They do not cover the parts that Supabase itself runs: sign-in, file transfer and
live updates. Check those with two test accounts.

## Applying to the live project

The live project was built by hand. On December 26, 2026 the nine files from
`20261225190000` to `20261226100600` were applied to it, in order. Every row that
was there before is unchanged, and the tables, rules and functions equal those of
a database built from the files here.

Its history names those nine files by the time they ran, not by the number in
their file name, and it does not name the baseline yet. So correct the history once
before the first `db push`. This changes no table and no row:

```bash
supabase link --project-ref <project-ref>
supabase migration repair --status reverted \
  20261226033207 20261226033220 20261226033221 20261226033314 20261226033519 \
  20261226033521 20261226033522 20261226033523 20261226033535
supabase migration repair --status applied \
  20261105180000 20261225190000 20261225200000 20261226100000 20261226100100 \
  20261226100200 20261226100300 20261226100400 20261226100500 20261226100600
```

After that, for every newer file:

```bash
supabase db push --dry-run
supabase db push
```

`--dry-run` must list only the files that are new. Make a backup before the last
command.

## What the live project does not have

Compared on December 25, 2026, before the nine files above ran. The live project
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

## Ending a pair

When both people end the pair, it gets the status `disconnecting` and everything they
shared closes at once. The last step belongs to `functions/couple-storage-cleanup`:
it deletes the files and then the pair for good. Until it is switched on, neither
person can pair again.

To switch it on (it has not been run yet, so try it with two test accounts first):

1. `supabase secrets set TOGETHER_WEBHOOK_SECRET=<a long random text>`
2. `supabase functions deploy couple-storage-cleanup`
3. In the dashboard, under Database > Webhooks, add a webhook for `UPDATE` on
   `public.couples` that calls this function with the header
   `Authorization: Bearer <the same text>`.
