<p align="center">
  <img src="assets/logo-256.png" alt="Harrier logo" width="160">
</p>

<h1 align="center">Harrier</h1>
<p align="center"><code>for jobs, gigs, contracts &amp; grants</code></p>

Harrier runs once a day, collects paid opportunities from many sources and emails you only the ones worth your time, each with a score and a one-line reason. Good jobs of any contract type (international contractor roles paid in USD or EUR, Brazilian CLT or PJ positions), freelance gigs, consulting calls and public funding grants all go into the same digest.

It is a sibling of [Kestrel](https://github.com/4rthurmonteiro/kestrel): written in Dart, open source and built to run on your own machine.

## Why the name

A harrier is a hawk that hunts by gliding low over open fields, scanning the ground until something moves. That is the whole job here: fly over the job boards every day so you don't have to.

## How it works

1. **Collect** from sources with an API, an RSS feed or an email alert. No fragile scraping.
2. **Normalize** everything into one `Opportunity` model.
3. **Deduplicate** against a local SQLite history, so nothing shows up twice, not even a job posted in two places.
4. **Filter** with fixed rules from your criteria: work model, accepted contract types (contractor, CLT, PJ, freelance), currency and minimum pay, open to your country, deadline still ahead.
5. **Score** what is left from 0 to 100, with rules from your criteria and the technologies a local model reads in each posting. See [docs/SCORING.md](docs/SCORING.md).
6. **Email** a daily digest with at most 10 items. Links in the email mark an item as applied or dismissed.

## Sources

| Source | Kind | How |
| --- | --- | --- |
| Remote OK, Remotive, Himalayas | Remote jobs | Public JSON APIs |
| We Work Remotely | Remote jobs | RSS |
| Hacker News "Who is hiring" and "Freelancer? Seeking freelancer?" | Jobs and gigs | Algolia HN Search API |
| Greenhouse, Lever, Ashby | Watched companies | Public job board APIs |
| Brazilian job boards on GitHub (backend-br, frontendbr, react-brasil, androiddevbr) | CLT, PJ and freelance jobs | GitHub issues API |
| LinkedIn, Arc, Toptal, lemon.io, Proxify, Turing, Upwork | Jobs and gigs | Email alerts read through the Gmail API |
| PNCP (Brazil) | Public tenders | Public query API |
| Sebrae | Consultant accreditation calls | Calls pages per state |
| FAPEAL, CNPq, Finep and others | Funding grants | RSS or page change detection |

Endpoints, terms of use and how each one is read: [docs/SOURCES.md](docs/SOURCES.md).

## Roadmap

### Phase 1: jobs MVP
- [x] Melos monorepo, `Opportunity` model, SQLite with deduplication
- [x] Connectors: RemoteOK, Remotive, Himalayas, WWR, Hacker News, Greenhouse, Lever, Ashby
- [x] Connectors for Brazilian job boards (CLT and PJ)
- [x] Fixed filter: work model, contract type, currency and minimum pay, open to Brazil or worldwide
- [x] Plain text digest sent through Gmail
- [x] Daily cron on a home server

### Phase 2: scoring and email alerts
- [x] Scoring with fixed rules and Apple's on-device model
- [ ] Reader for job alert emails (LinkedIn, Arc, Toptal, lemon.io, Proxify, Turing, Upwork)
- [ ] HTML digest with status links

### Phase 3: consulting and grants
- [ ] PNCP connector filtered by contract subject
- [ ] Watchers for Sebrae, FAPEAL, CNPq, Finep and city calls
- [ ] Deadline reminders for grants and tenders

### Phase 4: showcase
- [ ] Docs on writing a new connector
- [x] Flutter desktop app for macOS, Linux and Windows, on the same history as the CLI: jobs by score, status and sources

## Development

Harrier is a Dart [pub workspace](https://dart.dev/tools/pub/workspaces) with [Melos](https://melos.invertase.dev) scripts. You need Flutter 3.50 or later, which brings Dart 3.14.

```sh
flutter pub get
dart run melos run analyze
dart run melos run format:check
dart run melos run test       # the packages
dart run melos run test:app   # the desktop app
```

| Package | Responsibility |
| --- | --- |
| `harrier_core` | `Opportunity` model, hashing, filter rules and the `Source` interface |
| `harrier_sources` | One connector per source |
| `harrier_scoring` | Score from the criteria file and a local model that reads each posting |
| `harrier_store` | SQLite history with deduplication and status |
| `harrier_digest` | Digest email sent through the Gmail API |
| `harrier_cli` | `run`, `score`, `digest`, `list`, `mark`, `sources` and `notify` commands |
| `harrier_app` (in `apps/`) | Desktop app to read the opportunities, mark them and follow the sources |

Copy `criteria.example.yaml` to `criteria.yaml` and adjust it. Secrets only go in environment variables.

## Usage

```sh
dart run harrier_cli:harrier run                 # collect, dedupe, filter, score and store
dart run harrier_cli:harrier run --only remoteok # just one source
dart run harrier_cli:harrier list                # what is waiting, with short ids
dart run harrier_cli:harrier score               # score them again after changing the criteria
dart run harrier_cli:harrier mark 1a2b3c4d applied
dart run harrier_cli:harrier digest --dry-run    # print today's digest
dart run harrier_cli:harrier digest              # email it through Gmail
dart run harrier_cli:harrier sources             # each source and its last run
```

The desktop app opens the same history, so what you mark in one shows in the other:

```sh
cd apps/harrier_app
flutter run -d macos              # or linux, or windows
flutter build macos --release     # writes build/macos/Build/Products/Release/Harrier.app
```

It lists the opportunities by score with the reason for each one, opens the posting, marks it as applied or dismissed and shows how the scores and the sources are doing. The cutoff comes from `criteria.yaml` in `~/.harrier`.

To run it every morning with cron or launchd, and hear about failures, see [docs/DEPLOY.md](docs/DEPLOY.md).

Harrier reads `criteria.yaml` from the current directory, then from `~/.harrier` (or `HARRIER_HOME`). The database lives at `~/.harrier/harrier.db`. Both can be set with `--criteria` and `--db`. Exit code 0 means every source and the scoring worked, 1 means something failed (the message goes to stderr) and 64 means a usage error, so a cron job can alert on anything other than 0. To send the digest, set the Gmail variables described in [docs/GMAIL.md](docs/GMAIL.md).

## Principles

- **Free to run.** Public endpoints and your own accounts.
- **Your data stays with you.** Harrier runs on your machine or your own server.
- **Quiet by default.** No email on days with nothing above the cutoff.
- **Dart all the way.** The one exception is a small Swift helper, the only way to reach Apple's model.

## License

[MIT](LICENSE)
