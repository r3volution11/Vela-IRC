// Checks the apple-app-site-association file that lets channel links open
// Vela, and the check that guards it (scripts/check-site.mjs runs the same
// check on the built site).
//   npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { APP_IDS, checkAppSiteAssociation } from './app-site-association.mjs'

const source = readFileSync(new URL('../public/.well-known/apple-app-site-association', import.meta.url), 'utf8')
const file = JSON.parse(source)

/** The file with its one details entry changed by `change`. */
function variant(change: (entry: Record<string, unknown>) => void): string {
  const copy = structuredClone(file)
  change(copy.applinks.details[0])
  return JSON.stringify(copy)
}

test('the association file names Vela, then Vela Dev, and claims only /join', () => {
  assert.deepEqual(checkAppSiteAssociation(source), [])
  assert.deepEqual(file.applinks.details[0].appIDs, [
    'FPFFBK7K5A.io.github.r3volution11.Vela',
    'FPFFBK7K5A.io.github.r3volution11.Vela.dev',
  ])
  assert.deepEqual(APP_IDS, file.applinks.details[0].appIDs)
})

test('a broken association file is caught', () => {
  assert.match(checkAppSiteAssociation('{ "applinks": ')[0], /isn't valid JSON/)
  assert.ok(checkAppSiteAssociation(variant((entry) => (entry.appIDs = [...APP_IDS].reverse()))).some((p) => p.includes('appIDs')))
  assert.ok(checkAppSiteAssociation(variant((entry) => (entry.appIDs = [APP_IDS[0]]))).some((p) => p.includes('appIDs')))
  // Claiming the whole site would send every guide page to the app.
  for (const path of ['*', '/*', '/guide/*', '/join/*', '/join*']) {
    const problems = checkAppSiteAssociation(variant((entry) => (entry.components = [{ '/': path, '?': '?*' }])))
    assert.ok(problems.some((p) => p.includes('only /join/ and /join')), path)
  }
  // A component with no path matches every path.
  assert.ok(checkAppSiteAssociation(variant((entry) => (entry.components = [{ '?': '?*' }]))).length)
  // A bare /join/ explains channel links in the browser.
  assert.ok(
    checkAppSiteAssociation(variant((entry) => (entry.components = [{ '/': '/join/' }, { '/': '/join', '?': '?*' }]))).some((p) =>
      p.includes('without requiring a query'),
    ),
  )
  assert.ok(checkAppSiteAssociation(variant((entry) => (entry.components = [{ '/': '/join/', '?': '?*' }]))).some((p) => p.includes("doesn't claim /join")))
  assert.ok(checkAppSiteAssociation(variant((entry) => (entry.paths = ['/join/*']))).some((p) => p.includes('old appID/paths')))
  assert.ok(checkAppSiteAssociation(JSON.stringify({ ...file, webcredentials: { apps: APP_IDS } })).some((p) => p.includes('only "applinks"')))
  // An exclusion only narrows what's claimed.
  assert.deepEqual(
    checkAppSiteAssociation(variant((entry) => (entry.components = [{ '/': '/join/', '#': 'web', exclude: true }, ...(entry.components as object[])]))),
    [],
  )
})
