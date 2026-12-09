# Sources

What each connector reads, what the service asks in return, and what we found when we checked it. Checked on 2026-12-08.

Every connector sends `User-Agent: harrier (+https://github.com/4rthurmonteiro/harrier)`. The digest shows the source name next to each item and links to the posting on the source, which is what the services below ask for.

To check that the real APIs still answer in the shape the connectors expect:

```sh
cd packages/harrier_sources
dart run tool/live_check.dart
```

## Remote OK

- **Endpoint:** `GET https://remoteok.com/api`. No key.
- **Returns:** a list. The first item is a legal notice; the rest are the latest remote jobs, about 100. There is no paging and no search, so a daily run sees what was posted since the day before.
- **Fields used:** `id`, `position`, `company`, `url`, `description` (HTML), `location`, `salary_min` and `salary_max` (yearly USD, `0` when not published), `date`.
- **Terms (from the notice in the response):** link back to the job on Remote OK with a followed link and name Remote OK as the source. Do not use the Remote OK logo.

## Remotive

- **Endpoint:** `GET https://remotive.com/api/remote-jobs`. No key. Accepts `category`, `search` and `limit`.
- **Returns:** `{"jobs": [...]}`. Jobs appear 24 hours after they are posted on Remotive. On 2026-12-08 the public API returned only 15 jobs in total; Remotive sells a paid API with the full feed.
- **Fields used:** `id`, `title`, `company_name`, `url`, `description` (HTML), `job_type` (`full_time`, `part_time`, `contract`, `freelance`), `candidate_required_location`, `salary` (free text, like `$3.5k–$5k/month`), `publication_date` (UTC without a zone).
- **Terms (from the notice in the response and remotive.com/api-documentation):** link back to Remotive and name it as the source. Do not send the jobs to other job sites such as Google Jobs or LinkedIn. Call the API at most 4 times a day. Harrier calls it once.

## Himalayas

- **Endpoint:** `GET https://himalayas.app/jobs/api/search?country=BR&sort=recent&ai_training=hide&page=N`. No key needed; a free key only raises rate limits.
- **Why search and not the browse feed:** the browse feed (`/jobs/api`) has every remote job, about 20 per request and hundreds a day. Search with `country` returns only jobs open to that country, worldwide ones included, newest first. The connector walks pages until it reaches jobs older than two days, up to 10 pages.
- **Returns:** `{"jobs": [...]}`, up to 20 per page. Results can shift between pages, so the connector deduplicates on `guid`.
- **Fields used:** `guid`, `title`, `companyName`, `applicationLink`, `description` (HTML), `employmentType`, `locationRestrictions` (empty means worldwide), `minSalary`, `maxSalary`, `currency`, `salaryPeriod`, `pubDate` and `expiryDate` (Unix seconds).
- **Terms (himalayas.app/api):** use `applicationLink` unchanged for every apply link, show Himalayas as the source, show the jobs only on sites and apps you run, do not pass them on to other job boards, and remove jobs once they expire.

## We Work Remotely

- **Endpoints:** public RSS feeds, no key.
  - `GET https://weworkremotely.com/remote-jobs.rss`: the latest 100 jobs in every category, about 4 days' worth.
  - `GET https://weworkremotely.com/categories/remote-<category>-jobs.rss` for `full-stack-programming`, `back-end-programming`, `front-end-programming` and `devops-sysadmin`. These go further back; the full-stack feed held jobs from 2024.
  - `/categories/remote-programming-jobs.rss` was skipped: on 2026-12-08 it had 25 jobs, none newer than 2026-11-18, all also in the other feeds.
- **Returns:** RSS 2.0. Each `item` has `title` as `Company: Role`, `region` (like `Anywhere in the World`, `USA Only`, `Latin America Only`), `country`, `state`, `category`, `type` (`Full-Time` or `Contract`), `description` (HTML), `pubDate` (RFC 822), `expires_at`, `guid` (the job page) and `link` (the same page with UTM parameters).
- **How it is read:** jobs from every feed are deduplicated on the slug in `guid`, and jobs published more than 14 days ago are skipped. `Contract` maps to contractor; `Full-Time` says nothing about the contract, so it stays unknown. The region becomes the location. The region is what the company picked on WWR and is sometimes looser than the description, like `Anywhere in the World` for a role that says Canada.
- **Volume:** on 2026-12-08 the five feeds held 756 distinct jobs from the last 30 days, 133 from the last two days. With the example criteria about one in eight passed the filter, most on description keywords.
- **Terms:** robots.txt allows everything but account pages. The site's HTML pages, the terms included, answered 403 to an automated client, so no terms were read; the feeds themselves answer normally. Links go to the job page on We Work Remotely, without the UTM parameters.

## Hacker News

- **Endpoints:** the Algolia HN Search API, no key.
  - `GET https://hn.algolia.com/api/v1/search_by_date?tags=story,author_whoishiring` finds the monthly threads posted by the `whoishiring` account.
  - `GET https://hn.algolia.com/api/v1/search?tags=comment,story_<id>&hitsPerPage=1000` returns the comments of one thread. Only comments whose `parent_id` is the thread are posts; the rest are replies.
- **Threads read:** the newest "Ask HN: Who is hiring?" and the newest "Ask HN: Freelancer? Seeking freelancer?", if posted in the last 45 days. "Who wants to be hired?" is skipped. The freelancer thread was last posted in October 2025, so for now only the hiring thread comes in; if it comes back, it is picked up again.
- **How a post is read:** posts follow the convention `Company | Role | Location | Type | Pay`. The first line becomes the title, the first part the company, the part that says REMOTE, ONSITE or hybrid the location, and the pay is read from the text when written like `$150K - $190K`. In the freelancer thread only posts with SEEKING FREELANCER are kept; SEEKING WORK posts are people offering work.
- **Terms:** the HN API is public. Links go to the post on news.ycombinator.com.

## Brazilian job boards on GitHub

- **Endpoint:** `GET https://api.github.com/repos/<owner>/<repo>/issues?state=open&sort=created&direction=desc&per_page=100`, the official GitHub REST API. No key needed: without a token GitHub allows 60 requests an hour per IP, and a daily run makes one per repository. Set `HARRIER_GITHUB_TOKEN` to a token with no scopes to raise that limit.
- **Repositories read:** `backend-br/vagas`, `frontendbr/vagas`, `react-brasil/vagas` and `androiddevbr/vagas`. On 2026-12-08 they had 34, 11, 8 and 2 open issues, the newest from that week in the first three. Each open issue is one job, posted by the company or a recruiter.
- **How a post is read:**
  - Titles follow `[Location] Role na Company`, sometimes with ` @ `, ` - ` or ` at ` before the company.
  - The labels carry the contract and the work model. `CLT`, `PJ`, `Freela` or `Freelance`, and `Contrato` (a fixed term or international contractor role) map to the contract type. `Remoto`, `Híbrido`, `Presencial` and `Alocado` map to the work model. react-brasil prefixes labels with emoji (`⚖ PJ`, `🏢 Remoto`), which are ignored.
  - A post labeled both CLT and PJ leaves the contract unknown, since it fits either.
  - The location is the bracket. A bracket that only says Remoto, or a city without a country, is taken as Brazil.
  - Pay is read from the first line of the body with an amount, like `R$ 15.000 a R$ 18.000`. Amounts in BRL without a period are monthly.
  - Pull requests (the API lists them with issues), notices labeled `Avisos`, and issues opened more than 45 days ago are skipped: some stay open long after the job is filled.
- **Terms:** GitHub's API terms allow this use within the rate limits. Links go to the issue on GitHub, where the post says how to apply.

## Brazilian boards that were left out

Surveyed on 2026-12-08 for CLT and PJ jobs. The rule was a public API or feed whose terms allow automated reading; scraping HTML pages was ruled out from the start.

| Board | What exists | Why it is out |
| --- | --- | --- |
| Gupy | The job portal calls an internal JSON API. It is not documented, it moved between hosts (`portal.api.gupy.io` answers 404 now) and it only answers the portal itself. | No public API. Reaching it would mean imitating the portal. GeekHunter posts its jobs on Gupy too. |
| Remotar | `api.remotar.com.br/jobs` answers JSON without a key, about 5,000 remote and hybrid jobs. | Its terms of use forbid using scripts on the site, copies by robots or crawlers, and reproducing its content without permission. It could come in with written permission from Remotar. |
| Programathor | HTML pages only; robots.txt allows job pages. | No API or feed, so only scraping. |
| GeekHunter | Jobs are posted on Gupy. | Same as Gupy. |
| Trampos.co | No public API or feed found. | Only scraping. |

LinkedIn job alerts by email, planned for phase 2, cover many Brazilian CLT and PJ jobs these boards miss.
