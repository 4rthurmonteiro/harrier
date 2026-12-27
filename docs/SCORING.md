# Scoring

`harrier run` gives each job that passed the filter a score from 0 to 100 and a one line reason. The digest shows the best scores first and leaves out jobs below `cutoff_score`.

The score comes from fixed rules, so the same job always gets the same score. A language model does one thing only: it reads each posting and lists the technologies it asks for. Asked for a score directly, the small on-device model gave 0 to almost every job, but it reads technologies well, in English and in Portuguese.

The model is the one built into macOS, reached through Apple's Foundation Models framework. It is free, and no posting or profile leaves your machine.

## The rules

| Part | Points |
| --- | --- |
| A title from the criteria matches | What `scoring.title_points` gives its group, 0 to 60 (35 when not set) |
| No title matches, but a description keyword is in the title | 40 |
| Only the description mentions a keyword | 15 |
| Asks for any of `core_skills` | 30 |
| Asks for any of `related_skills`, and no core skill | 15 |
| The title has a word from `profile.seniority` | 10 |

Then the total is multiplied by 0.85 when it is not clear that the job is open to your countries, or by 0.2 when the title or the location says on site and you did not ask for that.

Titles, skills and points are in the `scoring` section of `criteria.yaml`. After changing them, `harrier score` scores every waiting job again.

## What you need

- A Mac with Apple silicon and macOS 26 or later, with Apple Intelligence turned on in System Settings.
- Xcode 26 or its command line tools, only to build the helper.

The model has a Swift API and no other, so a small Swift program, `packages/harrier_scoring/apple/harrier_stack.swift`, talks to it. Build it from the root of the clone:

```sh
mkdir -p ~/.harrier/bin
xcrun --sdk macosx swiftc -parse-as-library -O \
  packages/harrier_scoring/apple/harrier_stack.swift -o ~/.harrier/bin/harrier-stack
```

Harrier looks for it at `bin/harrier-stack` in `HARRIER_HOME`, or where `HARRIER_STACK_BIN` points. To check that the model answers:

```sh
echo '{"id":"1","title":"Flutter Engineer","description":"Dart and Firebase."}' | ~/.harrier/bin/harrier-stack
```

## Without it

On another system, or without the helper or the `scoring` section, `harrier run` says that nothing was scored and works as usual. The digest then shows the newest jobs first.

When the helper is there but does not work, for example because Apple Intelligence was turned off, `run` exits with 1 and the daily job tells you. A single posting the model refuses stays unscored, goes to the end of the digest and is tried again on the next run.

## Limits

- The model holds 4,096 tokens, so only the first 6,000 characters of a description are read, or fewer when they do not fit.
- It takes one to three seconds per job.
- macOS may limit the model for background programs. The helper then waits and tries again, up to three times.
- Technologies the posting never mentions are dropped, since a small model makes some up.
