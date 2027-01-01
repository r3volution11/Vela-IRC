# Vela's Short Links

`https://go.velairc.app/hi-x` sends people to a page of Vela's and adds one to that link's total for the day. `https://links.velairc.app` is the maintainer's private page for making links and seeing their clicks. Both are one Cloudflare Worker with a D1 database.

- **What's stored:** the links, and for each link and day two totals, people and bots. Nothing about who clicked, and no request logs (`observability` is off). The [Privacy page](https://velairc.app/help/privacy#short-links) promises this.
- **Where links can go:** velairc.app, Vela's App Store page, a TestFlight invitation or Vela's GitHub repository (`cleanDestination` in `src/rules.ts`). Links to velairc.app get `utm_` tags for its Google Analytics.
- **When something's wrong,** such as an unknown or turned-off link, people land on velairc.app.
- **Named or random.** A name you choose gets an ending for each network (`hi-x`, `hi-m`). **Create Random Link** picks three letters instead, different ones for each network. There are about 8,000, without vowels so they don't spell words.
- **Names are never reused,** since old posts still have them. Change where a link goes, or turn it off.
- **Totals are estimates.** Every Mastodon server that receives a post may fetch its links for a preview. The ones that say so count as bots.

## Working on It

| To | Run, in `links/` |
| --- | --- |
| Run the tests (nothing to install) | `npm test` |
| Install Cloudflare's tool | `npm ci` |
| Try the generator at `localhost:8787` | `npm run dev` |
| Follow the links it made, at `localhost:8788` | `npm run dev:go` (stop `dev` first) |

## Setup (Maintainer Only)

velairc.app's DNS has to be on Cloudflare, with the site's own records set to **DNS only**, so GitHub Pages keeps serving the site and its certificate.

1. **Protect the generator before it exists.** In Cloudflare's Zero Trust dashboard, add a self-hosted Access application for `links.velairc.app`, with one Allow policy for the maintainer's email address. Without Access, the Worker answers 403.
2. `npx wrangler login`
3. `npx wrangler d1 create vela-links`, and put the ID it prints in `wrangler.jsonc`. The ID isn't a secret.
4. `npx wrangler d1 migrations apply vela-links --remote`
5. `npm run deploy`
6. In velairc.app's **Security** rules, add a rate limit: URI Path starts with `/`, 30 requests in 10 seconds from one IP address, then block for 10 seconds. It keeps a flood from using up the free plan's requests. Only these two addresses go through Cloudflare's proxy, so it never touches velairc.app. Leave Bot Fight Mode off: it could block the bots that make link previews.
7. In a private window, check that `links.velairc.app` asks for a sign-in and `go.velairc.app` opens velairc.app.
