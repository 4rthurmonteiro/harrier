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

## Hacker News

- **Endpoints:** the Algolia HN Search API, no key.
  - `GET https://hn.algolia.com/api/v1/search_by_date?tags=story,author_whoishiring` finds the monthly threads posted by the `whoishiring` account.
  - `GET https://hn.algolia.com/api/v1/search?tags=comment,story_<id>&hitsPerPage=1000` returns the comments of one thread. Only comments whose `parent_id` is the thread are posts; the rest are replies.
- **Threads read:** the newest "Ask HN: Who is hiring?" and the newest "Ask HN: Freelancer? Seeking freelancer?", if posted in the last 45 days. "Who wants to be hired?" is skipped. The freelancer thread was last posted in October 2025, so for now only the hiring thread comes in; if it comes back, it is picked up again.
- **How a post is read:** posts follow the convention `Company | Role | Location | Type | Pay`. The first line becomes the title, the first part the company, the part that says REMOTE, ONSITE or hybrid the location, and the pay is read from the text when written like `$150K - $190K`. In the freelancer thread only posts with SEEKING FREELANCER are kept; SEEKING WORK posts are people offering work.
- **Terms:** the HN API is public. Links go to the post on news.ycombinator.com.
