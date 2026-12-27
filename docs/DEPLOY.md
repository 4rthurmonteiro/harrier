# Running Harrier every day

Harrier is meant to run once a day, in the morning: `harrier run` collects, then `harrier digest` emails what is new. `deploy/harrier-daily.sh` does both, keeps a log per day and tells you when something fails. Run it from cron or launchd on a machine you own; GitHub Actions is the plan B.

## 1. Build the executable

You need Flutter 3.50 or later to build, but not to run the result. It brings Dart, and the desktop app shares the workspace with the CLI.

```sh
git clone https://github.com/4rthurmonteiro/harrier.git
cd harrier
flutter pub get
cd packages/harrier_cli
dart build cli -o ~/.harrier/app
```

This writes `~/.harrier/app/bundle/bin/harrier` and the libraries it needs, SQLite included, next to it in `bundle/lib`. Keep the bundle together. Build it again after each `git pull`.

**Never build straight into `~/.harrier`.** `dart build cli` empties the output folder first, which would delete your criteria, your Gmail variables and the history. An earlier version of this guide said to do that: if you followed it, build into `app` from now on and delete the old `~/.harrier/bundle`.

On a Mac, also build the helper that lets Harrier score jobs with Apple's on-device model: see [SCORING.md](SCORING.md). Without it Harrier works, but nothing is scored.

## 2. Set up `~/.harrier`

```text
~/.harrier/
  criteria.yaml   copy of criteria.example.yaml, adjusted
  env             Gmail variables, readable only by you
  harrier.db      created on the first run
  logs/           one file per day, kept for 30 days
  app/            the executable from step 1, emptied by each build
  bin/            the scoring helper, on a Mac
```

Create `env` with the four variables from [GMAIL.md](GMAIL.md):

```sh
cat > ~/.harrier/env <<'EOF'
HARRIER_GMAIL_CLIENT_ID=...
HARRIER_GMAIL_CLIENT_SECRET=...
HARRIER_GMAIL_REFRESH_TOKEN=...
HARRIER_DIGEST_TO=you@example.com
EOF
chmod 600 ~/.harrier/env
```

Optionally add `HARRIER_GITHUB_TOKEN` (a GitHub token with no scopes) to raise the rate limit for the Brazilian job boards on GitHub; without it they work within GitHub's anonymous limit. The script reads this file into the environment before it runs Harrier. It is the only place the secrets live; nothing goes in the repository.

Then run the script once by hand and read the log:

```sh
./deploy/harrier-daily.sh; echo "exit $?"
cat ~/.harrier/logs/$(date +%Y-%m-%d).log
```

## 3. Schedule it

The examples run at 07:30 in the machine's local time.

### cron (Linux)

`crontab -e`, then add:

```cron
30 7 * * * /path/to/harrier/deploy/harrier-daily.sh
```

cron sends anything a job prints by email when `MAILTO` is set and the machine can send mail. The script prints nothing and writes to its log, so failures come through `harrier notify` instead (below).

### launchd (macOS)

```sh
sed -e "s|__REPO__|$PWD|" -e "s|__HOME__|$HOME|g" deploy/launchd/harrier.daily.plist \
  > ~/Library/LaunchAgents/harrier.daily.plist
launchctl load ~/Library/LaunchAgents/harrier.daily.plist
launchctl start harrier.daily   # run once now to try it
```

Run the `sed` from the root of the clone. If the Mac sleeps at 07:30, launchd runs the job when it wakes. To stop it: `launchctl unload ~/Library/LaunchAgents/harrier.daily.plist`.

## 4. When something fails

The script runs the digest even when a source failed, since the other sources still collected. It exits with 1 when any step failed. Then it:

1. emails you the end of the log through `harrier notify`, with the same Gmail settings as the digest;
2. if `HARRIER_ALERT_URL` is set (in `env` or the environment), posts the same text there with `curl`. An [ntfy](https://ntfy.sh) topic URL works as is and reaches your phone. This is the way to hear about it when Gmail itself is what broke.

A source that is down for a day shows up as `failed <source>: ...` in the log and in the alert. Nothing else is needed: the next run tries again.

Settings the script reads:

| Variable | Default | What it does |
| --- | --- | --- |
| `HARRIER_HOME` | `~/.harrier` | Criteria, database, logs and executable |
| `HARRIER_BIN` | `$HARRIER_HOME/app/bundle/bin/harrier` | The executable |
| `HARRIER_STACK_BIN` | `$HARRIER_HOME/bin/harrier-stack` | The scoring helper, see [SCORING.md](SCORING.md) |
| `HARRIER_ENV_FILE` | `$HARRIER_HOME/env` | File loaded into the environment first |
| `HARRIER_ALERT_URL` | none | Receives the end of the log by POST on failure |
| `HARRIER_LOG_DAYS` | `30` | Days of logs to keep |

## Plan B: GitHub Actions

`deploy/github-actions/harrier-daily.yml` runs the same steps on a GitHub runner. Use it only in a **private** repository, a private copy of Harrier for example: the logs of a public repository are public, and they show what was collected.

1. Copy the file to `.github/workflows/` in the private repository.
2. Add these repository secrets: `HARRIER_GMAIL_CLIENT_ID`, `HARRIER_GMAIL_CLIENT_SECRET`, `HARRIER_GMAIL_REFRESH_TOKEN`, `HARRIER_DIGEST_TO` and `HARRIER_CRITERIA`, the whole content of your `criteria.yaml`.
3. Run it once from the Actions tab (**Run workflow**) to check it.

How it differs from running at home:

- Jobs are not scored, since the runner has no Apple model. The digest shows the newest first.
- The schedule is in UTC, and GitHub may start scheduled runs late when it is busy.
- The database is kept in the Actions cache between runs. A cache unused for 7 days is dropped, which only matters if the workflow stops for a week: then the next run starts with an empty history and may send items again.
- GitHub emails you when a scheduled run fails. `HARRIER_ALERT_URL` is not used there.
- GitHub turns off scheduled workflows after 60 days without activity in a public repository. That limit does not apply to private ones, but keep it in mind if you change that.
