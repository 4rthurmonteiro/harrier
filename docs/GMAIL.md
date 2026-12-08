# Sending the digest through Gmail

`harrier digest` sends the email through the Gmail API from your own Google account. It only asks for the `gmail.send` scope: Harrier can send mail as you, but it cannot read your inbox.

You need four environment variables:

| Variable | What it is |
| --- | --- |
| `HARRIER_GMAIL_CLIENT_ID` | OAuth client id from your Google Cloud project |
| `HARRIER_GMAIL_CLIENT_SECRET` | OAuth client secret from the same client |
| `HARRIER_GMAIL_REFRESH_TOKEN` | Refresh token granted for `gmail.send` |
| `HARRIER_DIGEST_TO` | Where the digest goes, usually your own address |

The message goes out from the account that granted the refresh token. Keep these values out of the repository: put them in the cron job's environment or in a file only your user can read.

## 1. Create the OAuth client

1. In the [Google Cloud console](https://console.cloud.google.com), create a project (any name, for example `harrier`).
2. Under **APIs & Services**, enable the **Gmail API**.
3. Set up the OAuth consent screen (Google Auth Platform): user type **External**, your own address as the support and developer contact.
4. Under **Data access**, add the scope `https://www.googleapis.com/auth/gmail.send`.
5. Under **Clients**, create an OAuth client of type **Web application** with this authorized redirect URI: `https://developers.google.com/oauthplayground`. Copy the client id and secret.

## 2. Keep the token alive

While the app is in **Testing**, Google expires its refresh tokens after 7 days. Under **Audience**, choose **Publish app** so it is **In production**. You do not need Google's verification to use it with your own account: when you authorize, Google warns that the app is not verified, and you continue through **Advanced**.

## 3. Get the refresh token

1. Open the [OAuth 2.0 Playground](https://developers.google.com/oauthplayground).
2. In the settings (gear icon), check **Use your own OAuth credentials** and paste the client id and secret.
3. In step 1, type `https://www.googleapis.com/auth/gmail.send` as the scope and choose **Authorize APIs**. Sign in with the account that will send the digest.
4. In step 2, choose **Exchange authorization code for tokens** and copy the **refresh token**.

## 4. Try it

```sh
export HARRIER_GMAIL_CLIENT_ID=...
export HARRIER_GMAIL_CLIENT_SECRET=...
export HARRIER_GMAIL_REFRESH_TOKEN=...
export HARRIER_DIGEST_TO=you@example.com

dart run harrier_cli:harrier run
dart run harrier_cli:harrier digest --dry-run   # what would be sent
dart run harrier_cli:harrier digest             # send it
```

Sent items move to the status `sent`, so they are not emailed again; `harrier list -s sent` shows them. On a day with nothing new, nothing is sent. If Google refuses the credentials, `digest` exits with 1, says why on stderr and keeps the items for the next run.

## Revoking

To cut Harrier off, remove the app at [Google account permissions](https://myaccount.google.com/permissions) or delete the OAuth client. An error with `invalid_grant` means the refresh token was revoked or expired: repeat step 3.
