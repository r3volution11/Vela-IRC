// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Vela 2.0's App Store screenshots: ten frames for each device, in the
// order the App Store shows them. Each has a caption (a title and a line,
// in the band at the top), the theme its band and screen are in, and how
// its screen is captured from demo mode. render.sh reads this file through
// render.mjs; nothing else needs changing to change a caption.
//
// theme: "night" (Vela Night), "day" (Vela Day), or "split": the same
// screen in both, Vela Night on the left and Vela Day on the right of a
// diagonal, under a Vela Night band (the hook).
//
// screen.args: demo arguments (DemoArguments.swift, SnapshotSupport.swift).
// Every capture also gets --demo-clock 9:41, the theme, --preset modern
// and #vela unless the arguments --select another conversation; the Mac's
// get --edition app-store, as the Mac App Store edition (no Updates).
// screen.window (Mac): a Settings pane drawn as its own window, at that
// size in points, over the main window, as it opens on a Mac.
// screen.test (iPhone and iPad): a shot that needs a touch, taken by
// Vela-iOSUITests/WebsiteScreenshotTests (its take(_:) names them); those
// are in Vela Night.
// screen.contentSize (iPhone and iPad): the Simulator's text size for the
// shot (`xcrun simctl ui <device> content_size`), put back afterwards.
//
// Every caption has to be true on its own platform: the theme editor,
// translucency, Ollama and LM Studio on this Mac, Alfred, Raycast and
// AppleScript are the Mac's alone, and iPhone and iPad have no push.

export const devices = {
  mac: { name: 'Mac', width: 2880, height: 1800, scale: 2 },
  iphone: { name: 'iPhone', width: 1320, height: 2868, scale: 3 },
  ipad: { name: 'iPad', width: 2752, height: 2064, scale: 2 },
}

// A Settings window's size, in points, title bar included: about as big as
// it opens, with the main window around it.
const settingsWindow = [900, 600]

// The hook's two captures, Vela Night and Vela Day, are taken a few
// seconds apart: with Reduce Motion on, #vela's GIF holds its first frame
// in both, so the earth matches across the diagonal.
const hook = ['--set', 'accessibility.reduceMotion=on']

export const frames = {
  mac: [
    {
      section: 'Hook',
      title: 'Your IRC, Day and Night',
      line: 'Vela Night and Vela Day, switched at sunset.',
      theme: 'split',
      screen: { args: hook },
    },
    {
      section: 'Make It Yours',
      title: '29 Themes, or Your Own',
      line: 'Pick one, or make one in the theme editor.',
      theme: 'night',
      screen: { args: [], window: { size: settingsWindow, args: ['--settings-pane', 'appearance', '--settings-scroll', '1325'] } },
    },
    {
      section: 'Make It Yours',
      title: 'Sidebar, Tabs or Just the Chat',
      line: 'Layouts, message styles and densities that mix freely.',
      theme: 'day',
      screen: { args: [], window: { size: settingsWindow, args: ['--settings-pane', 'presets'] } },
    },
    {
      section: 'Smart',
      title: 'Catch Me Up on What You Missed',
      line: 'Or Recap a whole network, over any span.',
      theme: 'night',
      screen: { args: ['--select', '#swift', '--set', 'intelligence.catchUpThreshold=1', '--catch-up'] },
    },
    {
      section: 'Smart',
      title: 'Apple Intelligence, or Your Own AI',
      line: 'OpenAI, Anthropic, Google Gemini, Ollama or LM Studio.',
      theme: 'night',
      screen: { args: [], window: { size: settingsWindow, args: ['--settings-pane', 'aiProviders', '--settings-scroll', '160', '--ai-providers'] } },
    },
    {
      section: 'Fast',
      title: 'Every Command, One Keystroke',
      line: '⇧⌘P runs any command. ⌘K jumps to any channel.',
      theme: 'day',
      screen: { args: ['--palette', 'commands'] },
    },
    {
      section: 'Fast',
      title: 'Every Mention in One Place',
      line: 'Activity (⇧⌘A) takes you to the message.',
      theme: 'night',
      screen: { args: ['--activity'] },
    },
    {
      section: 'For Everyone',
      title: 'Made for Everyone',
      line: 'VoiceOver, the keyboard alone, high contrast and color-blind-friendly nick colors.',
      theme: 'day',
      screen: { args: [], window: { size: settingsWindow, args: ['--settings-pane', 'accessibility'] } },
    },
    {
      section: 'Everywhere',
      title: 'In Sync, on Your Terms',
      line: 'iCloud Sync is off until you turn it on. You choose what goes.',
      theme: 'night',
      screen: {
        args: [],
        // Scrolled to Settings That Sync, past Passwords, which a build
        // without Vela's keychain group (this one) says it can't sync.
        window: { size: settingsWindow, args: ['--icloud', '--set', 'sync.enabled=true', '--set', 'sync.deviceOnly=["layout","badge"]', '--settings-pane', 'sync', '--settings-scroll', '545'] },
      },
    },
    {
      section: 'Private',
      title: 'No Account. No Ads. No Tracking.',
      line: 'AI providers get nothing until you say so.',
      theme: 'night',
      screen: { args: [], window: { size: settingsWindow, args: ['--settings-pane', 'aiPrivacy', '--settings-scroll', '300', '--ai-providers'] } },
    },
  ],
  iphone: [
    {
      section: 'Hook',
      title: 'Your IRC, Day and Night',
      line: 'Vela Night and Vela Day, switched at sunset.',
      theme: 'split',
      screen: { args: hook },
    },
    {
      section: 'Make It Yours',
      title: '29 Themes, One Tap Each',
      line: 'Switched at sunset, or with Dark Mode.',
      theme: 'day',
      screen: { args: ['--settings-pane', 'appearance', '--settings-scroll', '2740'] },
    },
    {
      section: 'Make It Yours',
      title: 'Your Channels, a Swipe Away',
      line: 'Or keep your networks in a rail.',
      theme: 'night',
      screen: { args: ['--panel', 'sidebar'] },
    },
    {
      section: 'Smart',
      title: 'Catch Me Up on What You Missed',
      line: 'A summary right where you stopped reading.',
      theme: 'night',
      screen: { args: ['--select', '#swift', '--set', 'intelligence.catchUpThreshold=1', '--catch-up'] },
    },
    {
      section: 'Smart',
      title: 'Apple Intelligence, or Your Own AI',
      line: 'OpenAI, Anthropic, Google Gemini or your own server.',
      theme: 'night',
      screen: { args: ['--settings-pane', 'aiProviders', '--ai-providers'] },
    },
    {
      section: 'Fast',
      title: 'Every Command, One Search Away',
      line: 'The command palette runs commands and flips any switch in Settings.',
      theme: 'day',
      screen: { args: ['--palette', 'commands'] },
    },
    {
      section: 'Fast',
      title: 'Every Mention in One Place',
      line: 'Tap the bell for mentions and replies.',
      theme: 'night',
      screen: { test: 'activity' },
    },
    {
      section: 'For Everyone',
      title: 'Big Text, All the Way Up',
      line: 'Vela follows your text size to the largest accessibility sizes.',
      theme: 'day',
      screen: { args: [], contentSize: 'accessibility-extra-extra-extra-large' },
    },
    {
      section: 'Everywhere',
      title: 'In Sync, on Your Terms',
      line: 'iCloud Sync is off until you turn it on. You choose what goes.',
      theme: 'night',
      screen: { args: ['--icloud', '--set', 'sync.enabled=true', '--set', 'sync.deviceOnly=["layout","badge"]', '--settings-pane', 'sync'] },
    },
    {
      section: 'Private',
      // Each "No" kept with its word (no-break spaces): on two lines, the
      // band broke it as "No Account. No / Ads. No Tracking."
      title: 'No\u00A0Account. No\u00A0Ads. No\u00A0Tracking.',
      line: 'AI providers get nothing until you say so.',
      theme: 'night',
      screen: { args: ['--settings-pane', 'aiPrivacy', '--settings-scroll', '690', '--ai-providers'] },
    },
  ],
  ipad: [
    {
      section: 'Hook',
      title: 'Your IRC, Day and Night',
      line: 'Vela Night and Vela Day, switched at sunset.',
      theme: 'split',
      screen: { args: hook },
    },
    {
      section: 'Make It Yours',
      title: 'A Rail, or the Mac’s Sidebar',
      line: 'Rail and Channels keeps one network beside the rail.',
      theme: 'night',
      screen: { args: ['--set', 'sidebar.wideStyle=railAndChannels'] },
    },
    {
      section: 'Make It Yours',
      title: 'Edge to Edge, or Floating',
      line: 'In any of 29 themes, by day or by night.',
      theme: 'day',
      screen: { args: ['--set', 'navigation.panes=floating'] },
    },
    {
      section: 'Smart',
      title: 'Catch Me Up on What You Missed',
      line: 'A summary right where you stopped reading.',
      theme: 'night',
      screen: { args: ['--select', '#swift', '--set', 'intelligence.catchUpThreshold=1', '--catch-up'] },
    },
    {
      section: 'Smart',
      title: 'Recap Any Channel, Any Span',
      line: 'Written by Apple Intelligence, or the AI you bring.',
      theme: 'day',
      screen: { args: ['--recap', '--recap-span', '240', '--recap-output', 'summary'] },
    },
    {
      section: 'Fast',
      title: 'The Mac’s Shortcuts, on iPad',
      line: 'With a keyboard: the menu bar, ⇧⌘P and ⌘P.',
      theme: 'night',
      screen: { args: ['--palette', 'commands'] },
    },
    {
      section: 'Fast',
      title: 'Every Mention in One Place',
      line: 'Activity (⇧⌘A) takes you to the message.',
      theme: 'night',
      screen: { test: 'activity' },
    },
    {
      section: 'For Everyone',
      title: 'Made for Everyone',
      line: 'VoiceOver, big text, high contrast and color-blind-friendly nick colors.',
      theme: 'day',
      screen: { args: ['--settings-pane', 'accessibility'] },
    },
    {
      section: 'Everywhere',
      title: 'In Sync, on Your Terms',
      line: 'iCloud Sync is off until you turn it on. You choose what goes.',
      theme: 'night',
      screen: { args: ['--icloud', '--set', 'sync.enabled=true', '--set', 'sync.deviceOnly=["layout","badge"]', '--settings-pane', 'sync'] },
    },
    {
      section: 'Private',
      title: 'No Account. No Ads. No Tracking.',
      line: 'AI providers get nothing until you say so.',
      theme: 'night',
      screen: { args: ['--settings-pane', 'aiPrivacy', '--settings-scroll', '380', '--ai-providers'] },
    },
  ],
}
