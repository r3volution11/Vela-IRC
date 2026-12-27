## What does this change?

## How was it tested?

- [ ] `swift test --package-path Packages/VelaKit` passes
- [ ] App builds and runs (`xcodebuild -scheme Vela build`)
- [ ] New source files include the MPL-2.0 header
- [ ] UI changes use theme tokens (no hard-coded colors) and are screenshotted in a dark and a light theme
- [ ] velairc.app (the pages in `website/`, the generated reference and the screenshots) and `CHANGELOG.md` describe what changed (`npm run impact -- --range next..HEAD` in `website/` lists what to check), `RELEASE-NOTES.md` has it in short if it's a highlight or a fix people would notice, or this pull request changes nothing people can see or configure
- [ ] UI changes work with VoiceOver, the keyboard alone, large text, Reduce Motion and Differentiate Without Color (see Accessibility in CONTRIBUTING.md)
