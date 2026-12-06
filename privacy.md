# Privacy policy

This policy covers the Toran Google sign-in (the `toran-prds` Google OAuth app): what Toran
reads from your Google account, what it does with it, and how to remove its access.

## Who runs it

Toran is self-hosted. Each Toran pool runs on machines its own administrator operates, and the
data below stays with that pool. The Toran project runs only `license.toran.run`, which hosts the
requester sign-in page.

## What Toran asks for

The app requests only these Google permissions:

- `drive.file`: create Google Docs, and read, edit, share and lock only the Docs Toran created.
  Toran cannot see any other file in your Drive.
- `openid` and `email`: confirm who you are and read your email address.

## How Toran uses it

- **A pool administrator** connects one Google account from the pool's dashboard. Toran uses it
  to create a Google Doc for each product requirements document (PRD) the pool researches, share
  it, read its edits and comments, and lock it when the PRD is approved. The access token is
  stored only on that pool's dashboard machine.
- **A requester** signs in with Google on the request page so Toran can share their PRD Docs with
  their email address. The email is kept on the pool's dashboard machine and is not posted to
  GitHub.

Toran does not sell Google user data, use it for advertising, or transfer it to anyone except to
share a Doc with the people the pool names. Toran's use and transfer of information received from
Google APIs adheres to the
[Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy),
including the Limited Use requirements.

## Keeping and deleting data

The Docs belong to the connected Google account and stay until that account deletes them. To
remove Toran's access, open [your Google account's connections](https://myaccount.google.com/connections)
and remove Toran, or disconnect Google on the pool's dashboard. A requester can ask the pool's
administrator to delete their stored email.

## Contact

Ask a privacy question on this repository's **Security** tab with **Report a vulnerability**,
which reaches the maintainers privately.
