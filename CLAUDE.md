# Memory Catalog

A personal flashcard and spaced-repetition study app, used mostly as an iPhone Home Screen web app (Chrome on a laptop is secondary). The owner is Ben. The project has two goals of equal weight: a study tool that actually gets used, and a way for Ben to learn web development, database design and app architecture. Explain the reasoning behind changes, not just the changes.

## How to work with Ben

- **Discuss before building.** For anything beyond a small fix, read the relevant code first, propose an approach with its trade-offs and alternatives, and wait for a clear go-ahead before implementing.
- **Ask when scope is unclear.** Don't guess at intent. Push back if a request seems unlikely to help learning or rests on a weak assumption.
- **Keep it proportionate.** Prefer incremental, non-overengineered solutions sized to real needs. Don't build for edge cases that won't happen in a one-person app.
- **Be precise about what's verified.** Clearly separate what you tested (syntax-checked, unit-tested, ran the build) from what is untested on a real iPhone. iOS Safari and Home Screen behavior is often different from desktop Chrome; say so when it matters.
- **Flag unvalidated content.** Example sentences, translations or readings you wrote yourself haven't been checked by a native speaker. Mark them.
- **Writing style:** direct and plain, no filler, no flattery, no em dashes.
- **Visual/UX work is iterative.** Build a first version, then expect changes after Ben sees it on his phone.

## Constraints

- **Everything stays free:** GitHub Pages, GitHub Actions on a public repo, Supabase Free plan. Don't propose paid services or upgrades.
- **The repo is public.** Never commit secrets. The Supabase publishable (anon) key in the code is intended to be public. A `service_role` key, passwords, or Ben's sync code must never appear in the repo.
- **No native app.** A free Apple account limits sideloaded apps to 7 days, so the app stays a web app.

## Current architecture (as of Dec 2026)

- One file: `index.html` (about 3,600 lines; HTML, CSS and JS together), plus `manifest.webmanifest` and icons. No build step. GitHub Pages serves the `main` branch.
- **Backend:** Supabase Postgres, called through thin REST wrappers (`sbSelect`, `sbInsert`, `sbUpdate`, `sbUpsert`, `sbDelete`, `sbRpc`) against the auto-generated Data API. Writes are fire-and-forget, with no offline queue.
- **Tables:** `topics`, `decks`, `facts`, `map_progress`, `custom_tags`, `daily_activity`; RPC `increment_activity`; view `facts_with_topic`. Every row has a `sync_id` column.
- **Identity today:** a random "sync code" stored in `localStorage` (`memory-catalog:sync-id`), with an open access policy. Anyone with the URL, the key and the code can read and write the data. Phase 0 replaces this.
- **Device-only state in `localStorage`:** filters, last setup and mid-lesson resume (`memory-catalog:ui-v1`), and sound on/off (`memory-catalog:sound`).
- **Features:** Leitner-box scheduling; Learn and Test modes; word type and topic filter chips; Needs Review and Mastered flags; session size chunks; direction and shuffle toggles; Japanese furigana tap-to-reveal using a per-word `reading` field; interactive world map for Geography; daily streak and XP stored in Supabase; bulk import of `.csv`/`.xlsx` through SheetJS with a strict RFC 4180 parser and a preview step.
- **Content areas:** Geography, Languages (German and Japanese, one area per language with level subtopics such as A1/A2), Technology (SQL interview prep). On non-language decks the Word Type field is relabeled "Difficulty".

## Known problems and gotchas

- **iOS wipes the Home Screen app's storage**, sometimes after only a day or two of not using it. Anything in `localStorage` is unreliable. This is the top-priority problem (see Phase 0).
- **Safari and the Home Screen app have separate storage.** A link that opens in Safari (for example an emailed magic link) won't sign in the Home Screen app. Use email and password sign-in so iOS Passwords can fill it in with Face ID.
- **Stale cache on iPhone:** the Home Screen app can keep showing an old version after a deploy while Safari shows the new one.
- **Supabase Free projects pause after about a week of low database activity.** This has happened once, and the data came back older than expected. Free projects also have no automatic backups.
- **Open issue:** never-studied cards currently count as "due" alongside genuine reviews.

## Roadmap

Work in this order unless Ben says otherwise. Each phase ships on its own.

**Phase 0: Logins and data safety (still in the single file)**
1. Supabase Auth with **email + password** (no magic links). The sign-in form uses the right `autocomplete` attributes (`username` / `current-password`) so iOS offers to save the password and fill it with Face ID.
2. Data migration: add `user_id` to every table, fill it from Ben's existing `sync_id`, then turn on row-level security so a user can read and write only their own rows (`auth.uid() = user_id`). Remove the open policy. The migration must **copy, never delete**, and Ben takes a backup first. Ben runs the SQL in the Supabase dashboard himself, so provide it as reviewed SQL files.
3. Move filters, last setup and lesson resume from `localStorage` into Supabase, keyed by user.
4. GitHub Actions: a daily keep-alive query so Supabase doesn't pause, and a weekly export of all tables committed to the repo as a backup. These need credentials stored as GitHub Actions secrets, never in code; note that backup files in a public repo are public, so discuss where they should go before building.
5. **Done when:** iOS wipes storage, Ben signs in once with Face ID, and everything (cards, progress, filters, resume) is exactly where he left it.

**Phase 1: Restructure.** Move to a Vite project split into modules (data layer, scheduling, each screen and exercise type), built and deployed to GitHub Pages by GitHub Actions. No visible behavior changes.

**Phase 2: Answer log and scheduling.** Record every answer (card, exercise type, correct or not, response time, timestamp). Switch from Leitner boxes to FSRS.

**Phase 3: Exercise types.** Word order first (reuses existing example sentences), then fill-in-the-blank, multiple choice, and listening using the browser's built-in speech synthesis.

**Phase 4: Paths and lessons.** A Duolingo-style path screen, lesson sequencing, and prompts to revisit sections where the failure rate is high.

**Also wanted, not yet scheduled:** a brighter Duolingo-like look (clean white background, bold elements; Ben approved a white reskin mockup); a card list on its own screen, not on the study-settings page; filtering German nouns by gender; multiple example sentences per card, one per line, each with its own audio (existing data separates sentences with " / ").

## Content rules

- **German nouns always include their nominative singular article in the Word field** (`der Hund`, `die Küche`, `das Zimmer`). Plural-only nouns use `die` and say "(plural)" in the translation. Never split the article into a separate field. Any sentence template that inserts a noun must handle case (`Ich sehe den Hund`, not `der Hund`).
- **Bulk import CSV columns, in this order:** `Word,Translation,Example,Example Translation,Word Type,Topic`. Multiple senses in one cell are separated by a semicolon. Word Type and Topic values must be spelled identically across rows because filters match them as exact strings.
- **Copyright:** use only original content or openly licensed sources, with credits. Grammar rules are facts and can be explained in our own words; don't copy a textbook's wording, examples or exercises. Tatoeba sentences are CC BY 2.0 FR and need attribution; Tatoeba audio licenses vary per speaker (some are non-commercial), so filter by license.
- **Review workflow:** Claude drafts lesson content with an ID on every item and flags anything it is unsure of. Ben cross-checks with another AI, and disagreements are settled against a real reference (Duden, Tatoeba) or a native speaker.

## Deploying

Today: changes land on `main` and GitHub Pages serves them. Working through pull requests, Ben reviews and merges on GitHub. After merging, the iPhone Home Screen app may still show the old version for a while.
