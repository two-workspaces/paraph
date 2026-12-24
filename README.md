# Deploy and Host Paraph on Railway

[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/paraph?referralCode=sLjDXb&utm_medium=integration&utm_source=button&utm_campaign=paraph)

[Paraph](https://github.com/mr-karan/paraph) is an open-source editor for Markdown documents that a team writes and reviews together: suggestions you accept or reject, comments in the margin, approvals that show when they are outdated, and an MCP server that lets AI agents propose changes. This template runs the official image, pinned to a release, with Postgres, and creates your administrator on the first boot.

## About Hosting Paraph

- **No open door.** The administrator is created from `PARAPH__AUTH__LOCAL_ADMIN_EMAIL` and a generated password, and there is no public sign-up. Documents, images and `/mcp` refuse anyone without an account, a share link or a token. The settings that would open Paraph to everybody (`PARAPH__AUTH__DEV_OPEN_ACCESS` and demo mode) are refused at the start.
- **Two services.** Paraph has a public HTTPS domain. Postgres is reachable only inside the project, with a generated password. Documents are in Postgres, the images people paste are on Paraph's volume, and both stay across a redeploy.
- **A clear page instead of a crash loop.** If a variable is wrong, the volume is missing or Postgres refuses the password, the domain says what to fix.

## Common Use Cases

- Specs, proposals and policies that need a review and a recorded approval
- Letting a coding agent suggest edits to a document while a person decides
- Sharing a Markdown draft with someone outside the team through a link that lets them only suggest, comment or read

## Dependencies for Paraph Hosting

- Postgres (included)
- Optional: an OpenID Connect provider, so more people can have accounts

### Deployment Dependencies

- [Paraph on GitHub](https://github.com/mr-karan/paraph)
- [Self-hosting guide](https://github.com/mr-karan/paraph/blob/main/docs/self-hosting.md)
- [MCP and AI agents](https://github.com/mr-karan/paraph/blob/main/docs/mcp-agents.md)
- [Template source on GitHub](https://github.com/two-workspaces/paraph)

### Implementation Details

**Sign in.** Set `PARAPH__AUTH__LOCAL_ADMIN_EMAIL` to your address before deploying. Then open the Paraph service's domain and sign in with it and `PARAPH__AUTH__LOCAL_ADMIN_PASSWORD` from the service's **Variables** tab. A new value there changes the password.

**Two people in one paragraph.** Paraph is young (first released in December 2026), and version 0.3.4 has a fault in live editing: when somebody adds or removes text in front of your cursor in the same paragraph, your cursor doesn't move along, and what you type next lands in the wrong place. Editing different paragraphs at the same time works. Until Paraph fixes it, take a paragraph each, or click where you want to write after somebody else changed that paragraph.

**More people.** Share a document by link, with the role you choose. For accounts, set `PARAPH__OIDC__ISSUER_URL`, `PARAPH__OIDC__CLIENT_ID` and `PARAPH__OIDC__CLIENT_SECRET`; the redirect address at your provider is your Paraph address followed by `/api/v1/auth/oidc/callback`. With Google, also set `PARAPH__OIDC__ALLOWED_GROUPS` or restrict the app on Google's side: otherwise anyone with a Google account can get in.

**AI agents.** Create a token under `/settings/tokens` and point your MCP client at `https://your-domain/mcp` with `Authorization: Bearer TOKEN`. A token with the Suggest role can propose changes but not make them.

**Email.** Set `PARAPH__SMTP__ENABLED=true` with the other `PARAPH__SMTP__` variables. [Railway allows outbound SMTP on the Pro plan and up](https://docs.railway.com/networking/outbound-networking).

**Custom domain.** Add it to the Paraph service, then set `PARAPH__APP__PUBLIC_URL` to it, with `https://`: live editing is refused from any other address.

**Memory.** Measured on Railway: at rest Paraph uses about 0.1 GB and Postgres 0.05 GB. Both also ran with 0.5 GB per service while 349 long documents and 76 images of 3 MB were saved in two and a half minutes, without a failed request.

**Backups.** Turn on [volume backups](https://docs.railway.com/volumes/backups) for both volumes: Postgres holds the documents, Paraph's volume the images.

**Upgrades.** Paraph changes its database when a new version starts, and an older version may not open it afterwards. Back up first.

## Why Deploy Paraph on Railway?

Railway gives Paraph the HTTPS address and WebSocket connections that live editing needs, keeps Postgres on a private network, and redeploys without losing documents or images. There is no price per editor: you pay for the memory and storage the two services use.

This is an independent community template, not affiliated with the Paraph project. The wrapper is MIT licensed; Paraph is AGPL-3.0 licensed.
