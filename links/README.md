# Vela's Short Links and Posts

`https://go.velairc.app/hi-x` sends people to a page of Vela's and adds one to that link's total for the day. `https://links.velairc.app` is the maintainer's private page for making links, managing them and seeing their clicks. Both are one Cloudflare Worker with a D1 database.

- **What's stored:** the links, and for each link and day three totals: people, how many of them scanned the QR code, and bots. Nothing about who clicked, and no request logs (`observability` is off). The [Privacy page](https://velairc.app/help/privacy#short-links) promises this.
- **Where links can go:** velairc.app, Vela's App Store page, a TestFlight invitation or Vela's GitHub repository (`cleanDestination` in `src/rules.ts`). Links to velairc.app get `utm_` tags for its Google Analytics.
- **When something's wrong,** such as an unknown or turned-off link, people land on velairc.app.
- **Named or random.** A name you choose gets an ending for each network (`hi-x`, `hi-m`). **Create Random Link** picks three letters instead, different ones for each network. There are about 8,000, without vowels so they don't spell words.
- **Names are never reused,** since old posts still have them. Change where a link goes, or retire it. Only a link nothing has ever opened can be deleted.
- **Places.** X and Mastodon are boxes to tick, and any other place is typed in. Each gets a link of its own and its own `utm_source`.
- **QR codes** hold the short link with `?qr` on the end, which is how a scan is told from a click. They never change, whatever the link leads to.
- **Broken pages.** Once a day (`triggers` in `wrangler.jsonc`), or with **Check for Broken Links**, the Worker asks each page the links in use lead to whether it's there. It asks the page, not the short link, so nothing is counted.
- **Totals are estimates.** Every Mastodon server that receives a post may fetch its links for a preview. The ones that say so count as bots.

## Posts

**Posts** on the same private page is where Vela's posts for X and Mastodon are written, approved and scheduled.

- **Nothing goes out without the maintainer's approval** of exactly those words and pictures. Any change takes the approval away: the page, a database trigger and a last check before sending each see to it.
- **Never twice.** A post is claimed in the database before it's sent (`src/publish.ts`). If a network doesn't say whether it posted, the post is marked for a person to look at, and never sent again on a guess. One that's over an hour late isn't sent.
- **Only Vela's accounts,** @VelaIRCApp and @VelaIRC@mastodon.social (`ACCOUNTS` in `src/networks.ts`). Signing in as anyone else is refused.
- **Working on drafts from a terminal:** `node tools/posts.mjs` lists, shows and writes them. It can't change what's approved, and it can't approve. Coding agents use it, and never approve, schedule or send a post another way.
- **The keys** are the Worker's secrets, and the X sign-in, which X renews every two hours, is kept encrypted in the database.

## Working on It

| To | Run, in `links/` |
| --- | --- |
| Run the tests (nothing to install) | `npm test` |
| Install Cloudflare's tool | `npm ci` |
| Run the daily check, with `npm run dev -- --test-scheduled` going | `curl localhost:8787/__scheduled` |
| Try the generator at `localhost:8787` | `npm run dev` |
| Follow the links it made, at `localhost:8788` | `npm run dev:go` (stop `dev` first) |

## Setup (Maintainer Only)

velairc.app's DNS has to be on Cloudflare, with the site's own records set to **DNS only**, so GitHub Pages keeps serving the site and its certificate.

1. **Protect the generator before it exists.** In Cloudflare's Zero Trust dashboard, add a self-hosted Access application for `links.velairc.app`, with one Allow policy for the maintainer's email address. Without Access, the Worker answers 403.
2. `npx wrangler login`
3. `npx wrangler d1 create vela-links`, and put the ID it prints in `wrangler.jsonc`. The ID isn't a secret.
4. `npx wrangler d1 migrations apply vela-links --remote`, now and after adding a migration, before you deploy
5. `npm run deploy`
6. In velairc.app's **Security** rules, add a rate limit: URI Path starts with `/`, 30 requests in 10 seconds from one IP address, then block for 10 seconds. It keeps a flood from using up the free plan's requests. Only these two addresses go through Cloudflare's proxy, so it never touches velairc.app. Leave Bot Fight Mode off: it could block the bots that make link previews.
7. For posts, make the picture store with `npx wrangler kv namespace create vela-links-pictures`, and put its ID in `wrangler.jsonc`. Scheduling needs the account to have a `workers.dev` name, which opening **Workers & Pages** in the dashboard makes.
8. **X:** in the [Developer Console](https://console.x.com), signed in as @VelaIRCApp, make an app of the type **Web App, Automated App or Bot** that can read and write, with the callback `https://links.velairc.app/accounts/x/callback`. Then run `npx wrangler secret put X_CLIENT_ID` and `npx wrangler secret put X_CLIENT_SECRET`, and choose **Connect X** on the Accounts page. X charges for each post, so set a spending limit there.
9. **Mastodon:** as @VelaIRC, under **Preferences → Development**, make an application with only the `profile`, `write:media` and `write:statuses` scopes. Then run `npx wrangler secret put MASTODON_TOKEN` with its access token, and choose **Connect Mastodon**.
10. In a private window, check that `links.velairc.app` asks for a sign-in and `go.velairc.app` opens velairc.app.

## The Code

`src/index.ts` answers clicks and the schedule, `src/social.ts` and `src/socialPages.ts` are the posts, `src/publish.ts` sends them through `src/networks.ts`, `src/admin.ts` runs the generator and `src/pages.ts` draws it, `src/check.ts` looks for broken pages, and `src/rules.ts` holds the decisions. `src/vendor/uqr.mjs` is [uqr](https://github.com/unjs/uqr) 0.1.3 (MIT), copied in unchanged to draw the QR codes, so the tests still need nothing installed.
