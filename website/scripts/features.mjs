// Vela's features, as the docs cover them: a coarse list, one entry per
// thing a person would name ("tiles", "the member list", "Recap"), tying
// each to
//
// - label:     its name, for reports.
// - home:      the site pages about it, as paths under website/ with no
//              extension ("guide/tiles"). Pages there cover it without saying
//              so.
// - code:      the files that make it, as globs from the repository root
//              (`*` within a folder, `**` across folders, `{a,b}` either).
// - settings:  settings.json key prefixes ("tabs.") or whole keys
//              ("connection.keepOpenInBackground") that belong to it.
// - changelog: patterns for the bold leads of its CHANGELOG.md entries.
// - dev:       optional developer docs about it, as "path#anchor" from the
//              repository root.
//
// A page elsewhere that also covers a feature (a section or steps about it,
// not a passing link) says so in its frontmatter: `covers: [tiles]`. The
// build fails on an id that isn't here (.vitepress/config.mts), and
// `npm test` (features.test.ts) checks the map against the repository: every
// home is a page, every code glob matches a file, every guide page and every
// setting belongs to a feature, and every module and VelaUI folder is
// claimed. `npm run impact` (impact.mjs) turns a change into the pages,
// screenshots, clips and developer docs to review.
//
// Plain .mjs, so Node scripts, the tests and the site's config can all
// import it. Keep it coarse: a new feature gets an entry here when it gets
// a page or a section of its own.

const kit = (path) => `Packages/VelaKit/Sources/${path}`
const ui = (path) => kit(`VelaUI/${path}`)
const core = (path) => kit(`VelaCore/${path}`)
const store = (path) => kit(`VelaStore/${path}`)

export const FEATURES = {
  install: {
    label: 'Install and the Mac editions',
    home: ['guide/install'],
    code: [kit('VelaFoundation/AppEdition.swift'), 'Vela-AppStore/{Info.plist,Vela-AppStore.entitlements}'],
    settings: [],
    changelog: [/\binstall/i, /app store edition|mac app store|disk image|\bdmg\b|download/i, /requirements?\b|macos 26\.\d/i],
    dev: ['docs/RELEASING.md#the-mac-app-store-edition'],
  },
  updates: {
    label: "Updates, betas and What's New",
    home: ['guide/updates', 'guide/beta', 'changelog'],
    code: [
      ui('Updates/**'),
      ui('WhatsNew/**'),
      ui('Resources/{RELEASE-NOTES.md,WhatsNew/**}'),
      ui('Commands/UpdateChannelCommands.swift'),
      ui('Settings/UpdatesPane.swift'),
      core('{WhatsNew,AppVersion}.swift'),
      'Vela/SparkleUpdater.swift',
      'Vela-AppStore/AppStoreUpdater.swift',
    ],
    settings: ['updates.'],
    changelog: [/\bupdat(e|es|ing)\b/i, /\bbetas?\b/i, /what's new/i, /\bsparkle\b/i, /stable (version|channel)/i],
    dev: ['docs/RELEASING.md#updates', 'docs/RELEASING.md#beta-releases'],
  },
  'first-launch': {
    label: 'First launch and Set Up Vela',
    home: ['guide/first-launch'],
    code: [
      ui('SetupGuide/**'),
      ui('Welcome/{WelcomeScene,WelcomeSceneView,WelcomeSky,WelcomeStargazer,WelcomeKayaker,WelcomeGeometry,WelcomeColor,GlassTitle}.swift'),
      core('{SetupGuide,FirstLaunchSync}.swift'),
      store('SetupGuideRecord.swift'),
    ],
    settings: ['identity.'],
    changelog: [/set up vela|setup guide/i, /first launch|welcome (screen|scene)/i, /find your people/i, /choose a nickname/i, /customize appearance/i, /pick a conversation/i],
    dev: ['docs/ARCHITECTURE.md#first-launch-and-your-nickname'],
  },
  networks: {
    label: 'Networks, connecting and your nickname',
    home: ['guide/adding-a-network'],
    code: [
      kit('VelaIRC/**'),
      core('{NetworkSession,NickPrompt,Nickname}.swift'),
      store('{NetworkConfig,NetworkConfigStore,Keychain,KeychainStores,YourIdentity}.swift'),
      ui('Settings/{NetworksPane,NetworkEditorView,NetworkDraft,AddNetworkChooser,NetworkTouchReorder}.swift'),
      ui('Chat/{ConnectionBubble,NickRequestPrompt}.swift'),
    ],
    settings: ['connection.autoReconnect', 'identity.'],
    changelog: [/\bnetworks?\b/i, /\bconnect(s|ed|ing|ion)?\b|reconnect/i, /\bnick(name)?s?\b.*\b(taken|in use)|taken nick/i, /\bsasl\b|\btls\b|certificate|\bpassword/i, /\bservers?\b/i, /\bkeychain\b/i],
    dev: ['docs/ARCHITECTURE.md#from-the-socket-to-a-buffer', 'docs/ARCHITECTURE.md#your-nickname', 'docs/ARCHITECTURE.md#when-a-nickname-is-taken'],
  },
  bouncers: {
    label: 'Bouncers (ZNC and soju)',
    home: ['guide/bouncers'],
    code: [core('NetworkSession+{Bouncer,ReadMarkers,CatchUp}.swift')],
    settings: ['channels.bouncerCloseRemoves'],
    changelog: [/bouncer/i, /\bsoju\b/i, /\bznc\b/i, /chathistory|chat history/i, /read markers?/i],
  },
  'finding-channels': {
    label: 'Discover, Find Channels and Quick Connect',
    home: ['guide/finding-channels'],
    code: [ui('Discover/**'), core('Discovery/**'), core('NetworkSession+ChannelList.swift')],
    settings: ['discover.'],
    changelog: [/discover/i, /find channels/i, /quick connect/i, /channel list|list of channels|\blist\b command/i, /erkstats/i],
  },
  'joining-channels': {
    label: 'Joining, leaving and private conversations',
    home: ['guide/joining-channels'],
    code: [
      core('NetworkSession+{JoinOutcome,Rejoins}.swift'),
      core('AppModel+{RecentlyClosed,UndoOffer}.swift'),
      ui('Components/{BufferActions,ChannelActions,UndoNoticeTimer}.swift'),
    ],
    settings: ['channels.'],
    changelog: [/\bjoin(s|ed|ing)?\b/i, /\b(leav(e|es|ing)|remov(e|es|ing)|clos(e|es|ed|ing)|part(s|ed)?)\b.*\bchannels?\b|\bchannels?\b.*\b(leave|remove|close|closed)\b/i, /\bshar(e|es|ing) (a )?channels?/i, /rejoin/i, /private (conversation|message)s?/i, /recently closed|reopen/i, /server console|\bconsole\b/i, /\bchannel keys?\b/i],
  },
  sync: {
    label: 'iCloud Sync',
    home: ['guide/icloud-sync'],
    code: [store('Sync/**'), core('CloudSyncController.swift'), ui('Settings/SyncPane.swift'), ui('Commands/SyncCommands.swift')],
    settings: ['sync.'],
    changelog: [/icloud|\bsync(s|ed|ing)?\b/i, /\b(one|other|another|every) devices?\b/i],
    dev: ['docs/ARCHITECTURE.md#icloud-sync'],
  },
  window: {
    label: 'The window, sidebar and rail',
    home: ['guide/the-window'],
    code: [
      ui('Window/**'),
      ui('Sidebar/**'),
      ui('VelaScenes.swift'),
      ui('Chat/ChatPaneView.swift'),
      ui('Foundation/PopoverBehavior.swift'),
      ui('Components/Reordering.swift'),
      ui('Foundation/{WindowControlsRoom,PaneDefaults,ShownWindowLayout}.swift'),
      ui('Settings/{LayoutPane,LayoutSchematic}.swift'),
      'Vela/VelaApp.swift',
    ],
    settings: ['sidebar.', 'navigation.style', 'navigation.whenNoRoom', 'navigation.hidePrefixWhenCut'],
    changelog: [/\bwindows?\b/i, /\bsidebar\b/i, /\brail\b/i, /title bar|traffic lights?|window controls/i, /\bfocus\b layout|in focus\b/i, /login items?/i, /\btopics?\b/i],
    dev: ['docs/ARCHITECTURE.md#whats-selected-and-whats-on-screen'],
  },
  'window-sizes': {
    label: 'Window sizes: layouts that fit each window and tile',
    home: ['guide/window-sizes'],
    code: [
      store('{WindowSize,WindowSizeSettings}.swift'),
      ui('Foundation/{WindowSizes,ShownWindowLayout,PaneDefaults}.swift'),
      ui('Window/WindowSizeProbes.swift'),
      ui('Settings/BySizeSection.swift'),
      ui('Notices/WindowNoticeViews.swift'),
    ],
    settings: ['chat.layoutBySize.', 'chat.densityBySize.', 'navigation.layoutBySize.', 'navigation.fitToWindowSize'],
    changelog: [/window sizes?|by window size|layouts? fits? the window/i, /\b(narrow|medium|wide|short) (windows?|tiles?)\b/i, /columns needs a wider window|keep columns/i, /responsive/i],
    dev: ['docs/ARCHITECTURE.md#window-sizes', 'CONTRIBUTING.md#notices'],
  },
  'touch-layout': {
    label: 'Getting around on iPhone and iPad',
    home: ['guide/getting-around'],
    code: [ui('Mobile/**'), ui('Foundation/CompactShell.swift'), 'Vela-iOS/VelaMobileApp.swift'],
    settings: ['sidebar.compactStyle', 'sidebar.wideStyle', 'sidebar.touchRowHeight', 'navigation.panes', 'navigation.panelButtons', 'navigation.rotation'],
    changelog: [/\biphone\b|\bipad\b|ipados|\bios\b/i, /tab overview/i, /touch and hold|swipe|\btap(s|ped|ping)?\b/i, /floating panes|\bpanels?\b/i, /stage manager|windowed apps/i],
    dev: ['docs/ARCHITECTURE.md#platforms', 'CONTRIBUTING.md#running-on-iphone-and-ipad'],
  },
  background: {
    label: 'Connections in the background',
    home: ['guide/getting-around'],
    code: [core('AppLifecycle.swift'), ui('Mobile/SystemEventsReporter.swift'), 'Vela-iOS/Info.plist'],
    settings: ['connection.keepOpenInBackground'],
    changelog: [/background/i, /coming back to vela|leave vela|suspend/i, /\bsleep|wak(e|es|ing) up/i],
  },
  'tab-stacks': {
    label: 'Tab stacks',
    home: ['guide/tab-stacks'],
    code: [ui('Tabs/**'), ui('Settings/TitleBarFallbackPicker.swift')],
    settings: ['tabs.', 'navigation.hidePrefixWhenCut'],
    changelog: [/\btabs?\b/i, /tab stacks?/i, /network row/i],
  },
  tiles: {
    label: 'Tiles',
    home: ['guide/tiles'],
    code: [
      ui('Chat/Tiles/**'),
      ui('Chat/TileContext.swift'),
      ui('Tabs/TileTabRow.swift'),
      ui('Commands/TileCommands.swift'),
      core('Tiles/**'),
      core('AppModel+Tiles.swift'),
      store('TileSettings.swift'),
    ],
    settings: ['navigation.activeTile', 'navigation.animateOtherTiles', 'navigation.playMediaInOtherTiles', 'navigation.restoreTiles', 'navigation.tile'],
    changelog: [/\btiles?\b/i, /split (right|down)/i],
  },
  'member-list': {
    label: 'The member list',
    home: ['guide/member-list'],
    code: [ui('Members/{MemberGroups,MemberListKeyboard,MemberListView}.swift')],
    settings: ['memberList.', 'navigation.whenNoRoom'],
    changelog: [/member list|\bmembers\b/i, /away status/i],
  },
  'user-menu': {
    label: 'The user menu and moderation',
    home: ['guide/user-menu'],
    code: [ui('Members/UserMenuView.swift'), core('{UserMenu,ChannelPrivileges,CTCPReplies}.swift'), core('NetworkSession+Moderation.swift')],
    settings: ['moderation.'],
    changelog: [/user menu|someone's menu/i, /^(mention|whois|ping|ctcp|invite to|copy nick)\b/i, /moderat/i, /\b(kicks?|kicked|bans?|banned|quiets?)\b|ban masks?/i, /\bwhois\b/i, /\bmention\b in/i],
  },
  'report-and-hide': {
    label: 'Report, ignore, hide and the Community Terms',
    home: ['guide/report-and-hide', 'terms'],
    code: [
      ui('Report/**'),
      ui('Chat/Messages/HiddenMessageRow.swift'),
      ui('Welcome/CommunityTermsView.swift'),
      core('{MessageReport,MessageHiding,NetworkContacts,CommunityTerms}.swift'),
      core('{AppModel,NetworkSession}+Hiding.swift'),
    ],
    settings: ['chat.hiddenWords'],
    changelog: [/\breport/i, /\bignor/i, /\bhid(e|es|den|ing)\b.*\b(message|word)s?|hidden words/i, /community terms/i],
  },
  messages: {
    label: 'Messages and layouts (Classic, Modern, Columns and Custom)',
    home: ['guide/messages-and-layouts'],
    code: [
      ui('Chat/Messages/**'),
      ui('Chat/MessageListView.swift'),
      ui('Components/Components.swift'),
      ui('Foundation/ChatStyle.swift'),
      ui('Settings/{MessagesPane,MessageFormatEditor,MessagePreview,TimestampPositionRows}.swift'),
      ui('Commands/{TimestampCommands,UnreadCommands}.swift'),
      store('{CustomMessageFormat,MessageTemplate,TimestampFormat,ModernChatSpacingMigration}.swift'),
      kit('VelaIRC/IRCFormatting.swift'),
      kit('VelaFoundation/NickColors.swift'),
    ],
    settings: ['chat.'],
    changelog: [/\bmessages?\b/i, /\blayouts?\b/i, /\b(classic|modern|columns|custom)\b/i, /timestamps?/i, /\bformats?\b/i, /nick colou?rs?/i, /\bfonts?\b|spacing|line height/i, /scroll(s|ing|back)?\b/i, /unread (marker|line)|the new line/i, /joins? and parts?/i, /\bnicks?\b/i, /where you left off|pick up where/i],
    dev: ['docs/ARCHITECTURE.md#from-a-buffer-to-the-screen', 'docs/ARCHITECTURE.md#patterns-that-keep-scrolling-cheap', 'Packages/VelaKit/AGENTS.md#lists-that-scroll'],
  },
  presets: {
    label: 'Presets and density',
    home: ['guide/presets'],
    code: [store('Presets.swift'), ui('Settings/{PresetsPane,PresetPixelArt}.swift')],
    settings: ['navigation.style'],
    changelog: [/presets?\b/i, /\bdensity\b|\bcompact\b|\bcomfortable\b/i, /window layout/i],
  },
  'message-box': {
    label: 'The message box and sending',
    home: ['guide/sending-messages'],
    code: [ui('Input/*.swift'), ui('Commands/{MessageBoxCommands,TypingCommands}.swift')],
    settings: ['input.', 'appearance.messageBoxBorder'],
    changelog: [/message box|composer/i, /\bsend(s|ing)?\b/i, /tab completion|\bcomplet(e|ion)/i, /\bdrafts?\b/i, /\bpast(e|es|ing)\b/i, /autocorrect|spell|smart punctuation|text replacement|predictions?/i, /\breturn\b|\benter\b/i],
    dev: ['docs/ARCHITECTURE.md#sending-from-the-composer'],
  },
  'slash-commands': {
    label: 'Slash commands',
    home: ['reference/slash-commands'],
    code: [core('{InputCommand,CTCPReplies}.swift')],
    settings: [],
    changelog: [/slash commands?/i, /(^|[\s`])\/[a-z]{2,}\b/i],
  },
  'reactions-replies-typing': {
    label: 'Reactions, replies and typing',
    home: ['guide/reactions-replies-typing'],
    code: [ui('Chat/Reactions/**'), ui('Chat/Messages/ReplyQuoteView.swift'), ui('Input/{TypingGate,TypingIndicatorView}.swift')],
    settings: ['input.sendTypingIndicators', 'input.showTypingIndicators'],
    changelog: [/reactions?|\breact\b/i, /\brepl(y|ies)\b/i, /typing (indicator|dots)|who's typing/i, /delet(e|ing) (your )?messages?/i],
  },
  'emoji-gifs': {
    label: 'Emoji and GIFs',
    home: ['guide/emoji-and-gifs'],
    code: [
      ui('Input/Picker/**'),
      ui('Input/{EmojiShortcodes,ComposerGIFChip}.swift'),
      ui('Chat/Reactions/EmojiCatalog.swift'),
      ui('Settings/GIFSettingsSection.swift'),
      ui('Foundation/KLIPYLogo.swift'),
      ui('Resources/KLIPY/**'),
      ui('Embeds/GIFWatermark.swift'),
      kit('VelaMedia/GIFSearch/**'),
      kit('VelaMedia/SentGIFPages.swift'),
      store('GIFAvailability.swift'),
    ],
    settings: ['gifs.'],
    changelog: [/\bemoji\b/i, /\bgifs?\b/i, /\bklipy\b|\bgiphy\b/i, /picker/i],
  },
  'inline-media': {
    label: 'Inline media and link previews',
    home: ['guide/inline-media', 'reference/media-sites'],
    code: [kit('VelaMedia/*.swift'), kit('VelaMedia/Resources/**'), kit('VelaMediaTool/**'), ui('Embeds/**'), ui('Settings/{MediaPane,SiteRulesEditor}.swift')],
    settings: ['media.'],
    changelog: [/\bmedia\b/i, /\bimages?\b|\bphotos?\b|image viewer/i, /\bvideos?\b|youtube|vimeo/i, /link (preview|card)s?|previews?/i, /\bgifs?\b/i, /\bblur/i, /site rules?|adult sites?/i, /reddit/i],
    dev: ['CONTRIBUTING.md#media-sites', 'Packages/VelaKit/AGENTS.md#media-sites'],
  },
  notifications: {
    label: 'Notifications, highlights and the Dock',
    home: ['guide/notifications'],
    code: [
      core('{Notifier,DockStatus}.swift'),
      core('AppModel+Dock.swift'),
      ui('Foundation/DockIcon.swift'),
      ui('Settings/NotificationsPane.swift'),
      ui('Commands/DockCommands.swift'),
    ],
    settings: ['notifications.', 'dock.', 'highlight.'],
    changelog: [/notif/i, /highlight/i, /\bmentions?\b/i, /\bdock\b|\bbadges?\b/i, /\bmut(e|ed|ing)\b/i, /unread counts?/i, /\bbounc(e|es|ing)\b/i],
  },
  activity: {
    label: 'Activity',
    home: ['guide/activity'],
    code: [ui('Activity/**'), core('Activity.swift'), core('AppModel+Activity.swift'), ui('Commands/ActivityCommands.swift')],
    settings: ['activity.'],
    changelog: [/\bactivity\b/i, /\bthe bell\b/i],
  },
  'search-or-commands': {
    label: 'Search or Commands and the palette',
    home: ['guide/command-palette'],
    code: [ui('Palette/**'), ui('Search/**'), ui('Commands/{VelaCommand,SettingCommands}.swift')],
    settings: [],
    changelog: [/search or commands/i, /\bpalette\b/i, /search(es|ing)? (your )?messages|message search/i, /go to a conversation|⌘p\b/i, /\bcommands?\b/i],
  },
  'find-in-conversation': {
    label: 'Find in Conversation',
    home: ['guide/command-palette'],
    code: [ui('Chat/Find/**')],
    settings: [],
    changelog: [/find in conversation/i, /find bar|⌘f\b/i],
  },
  'apple-intelligence': {
    label: 'Catch Me Up, translation and Writing Tools',
    home: ['guide/apple-intelligence'],
    code: [
      kit('VelaIntelligence/*.swift'),
      ui('Chat/{CatchUp,Translation}/**'),
      ui('Settings/Intelligence/{IntelligencePane,IntelligenceCatchUpSection,IntelligenceTranslationSection}.swift'),
      ui('Commands/{CatchUpCommands,TranslationCommands}.swift'),
      store('PrivateCloudComputeAvailability.swift'),
    ],
    settings: ['intelligence.catchUp', 'intelligence.privateCloudCompute', 'translation.', 'input.writingTools'],
    changelog: [/catch me up|catch-?up/i, /\bsummar(y|ies|ise|ize)/i, /apple intelligence/i, /translat/i, /writing tools/i, /private cloud compute/i],
    dev: ['Packages/VelaKit/AGENTS.md#intelligence'],
  },
  recap: {
    label: 'Recap',
    home: ['guide/recap'],
    code: [kit('VelaIntelligence/Recap/**'), ui('Recap/**'), ui('Settings/Intelligence/IntelligenceRecapSection.swift'), ui('Commands/RecapCommands.swift')],
    settings: ['intelligence.recap'],
    changelog: [/\brecaps?\b/i],
    dev: ['Packages/VelaKit/AGENTS.md#intelligence'],
  },
  'ai-providers': {
    label: 'AI providers',
    home: ['guide/ai-models'],
    code: [
      kit('VelaIntelligence/Providers/**'),
      ui('AIModels/AIModelMenus.swift'),
      ui('Settings/AI/{AIProviderSetupSheet,AIProvidersPane,AIProvidersSection,LocalModelsSection}.swift'),
      ui('Commands/AIModelCommands.swift'),
      store('AIProviderSettings.swift'),
    ],
    settings: ['intelligence.providers', 'intelligence.model', 'intelligence.catchUpModel', 'intelligence.recapModel'],
    changelog: [/ai providers?|\bproviders?\b/i, /\bmodels?\b/i, /openai|anthropic|claude|gemini|ollama|lm studio/i, /api keys?/i],
    dev: ['Packages/VelaKit/AGENTS.md#intelligence'],
  },
  'ai-privacy': {
    label: 'AI privacy',
    home: ['guide/ai-privacy'],
    code: [ui('Settings/AI/AIPrivacyPane.swift'), ui('AIModels/AIConsentSheet.swift')],
    settings: [],
    changelog: [/ai privacy/i, /what's sent/i, /consent/i],
  },
  'history-and-logs': {
    label: 'Message history and chat logs',
    home: ['guide/chat-logs'],
    code: [
      core('{HistoryStorage,SavedMessages}.swift'),
      core('ChatLog*.swift'),
      core('AppModel+{History,ChatLogs}.swift'),
      store('{VelaDatabase,DatabaseSchema,Records}.swift'),
      ui('Settings/{HistorySection,ChatLogsSection}.swift'),
      ui('Commands/{HistoryCommands,ChatLogCommands}.swift'),
    ],
    settings: ['history.', 'logging.', 'chat.scrollbackInMemory'],
    changelog: [/\bhistory\b/i, /chat logs?|\blogs?\b/i, /scrollback|kept in memory/i],
    dev: ['docs/ARCHITECTURE.md#from-a-buffer-to-disk'],
  },
  themes: {
    label: 'Themes, day and night, and accent colors',
    home: ['customize/themes', 'reference/built-in-themes'],
    code: [
      kit('VelaTheme/**'),
      ui('Foundation/{ThemeEnvironment,ThemeSurfaces,ThemeTransition,PromptColor}.swift'),
      ui('Settings/{AppearancePane,DayNightSettings}.swift'),
      ui('Commands/{ThemeCommands,AccentCommands}.swift'),
      core('DaylightController.swift'),
      kit('VelaFoundation/{DaylightSchedule,SolarTimes,TimeZoneLocations}.swift'),
    ],
    settings: ['appearance.theme', 'appearance.switching', 'appearance.day', 'appearance.night', 'appearance.sun', 'appearance.increaseContrast', 'appearance.colorCustomizations', 'appearance.messageBoxBorder'],
    changelog: [/\bthemes?\b/i, /vela (night|day)|dracula|nord|tokyo night|palenight|solarized/i, /accent colou?rs?/i, /high contrast|increase contrast/i, /light (and|or) dark|dark mode|light mode|sunrise|sunset/i, /translucen/i, /message box border/i, /\bcolou?rs?\b/i],
    dev: ['docs/ARCHITECTURE.md#theming', 'docs/THEMES.md#contrast-and-themes-as-designed'],
  },
  'theme-files': {
    label: 'The theme editor and theme files',
    home: ['customize/theme-editor', 'customize/creating-themes', 'customize/vs-code-themes', 'reference/theme-tokens'],
    code: [
      ui('ThemeEditor/**'),
      kit('VelaTheme/{ThemeLoader,ThemeSchema,ThemeProblem,ThemeError,ThemeDefinition,ThemeAudit,ThemeKey,ThemeToken,VSCodeThemeImporter}.swift'),
      kit('VelaThemeTool/**'),
    ],
    settings: [],
    changelog: [/theme editor/i, /theme files?|creating themes|your own themes?/i, /vs code/i, /\btokens?\b/i, /\$schema|schema/i, /as designed/i],
    dev: ['docs/THEMES.md', 'CONTRIBUTING.md#contributing-a-theme'],
  },
  'app-icon': {
    label: 'The app icon',
    home: ['customize/app-icon'],
    code: [
      ui('Resources/AppIcons/**'),
      ui('Settings/{DockIconPicker,HomeScreenIconPicker}.swift'),
      ui('Commands/AppIconCommands.swift'),
      ui('Foundation/AppIconInfo.swift'),
      'Vela/AppIcon*.icon/**',
      'Vela-iOS/AlternateIcons/**',
    ],
    settings: ['appearance.appIcon'],
    changelog: [/app icon|\bicons?\b/i, /colorways?|midnight|graphite|sunrise|paper|vivid/i],
  },
  holidays: {
    label: 'Holidays',
    home: ['customize/themes'],
    code: [core('Holidays.swift'), ui('Welcome/{HolidaySanta,HolidaySnow,WelcomeSanta}.swift')],
    settings: ['appearance.celebrateHolidays'],
    changelog: [/holiday/i, /\bsnow\b|\bsanta\b|december/i],
  },
  'settings-file': {
    label: 'The settings editor and settings.json',
    home: ['customize/settings-editor', 'customize/settings-json', 'reference/settings'],
    code: [
      ui('Settings/Editor/**'),
      ui('Settings/{AdvancedPane,SettingsRootView,SettingsComponents}.swift'),
      ui('Foundation/TextTyping.swift'),
      store('{SettingKey,SettingKeys,SettingsStore,SettingsFileWriter,SettingsMetadata,SettingsMigration,SettingsValidator,SettingsCompletion,NavigationSettings}.swift'),
      kit('VelaFoundation/{JSONC,JSONCDocument,JSONCEditing,JSONCLocation,JSONCScanner,JSONValue,FileWatcher}.swift'),
    ],
    settings: [],
    changelog: [/settings\.json|settings editor|json view/i, /networks\.json/i, /\bsettings? (key|file)s?\b/i],
    dev: ['docs/ARCHITECTURE.md#settings-and-their-metadata', 'docs/ARCHITECTURE.md#how-settings-changes-propagate', 'Packages/VelaKit/AGENTS.md#settings'],
  },
  accessibility: {
    label: 'Accessibility',
    home: ['guide/accessibility'],
    code: [
      ui('Settings/AccessibilityPane.swift'),
      ui('Foundation/{AccessibilityEnvironment,SystemContrast,TextSizeSupport,StatusAnnouncement,KeyboardFocusArea,FocusArea,ShortcutOnly,NamedMenuLabel,MenuPress}.swift'),
      ui('Chat/Messages/{MessageAccessibility,MessageRotors,MessageKeyboard,MessageKeyboardTouch}.swift'),
      ui('Components/AccessibilityDefaultAction.swift'),
      kit('VelaTheme/{ColorBlindNickPalette,ColorVision}.swift'),
    ],
    settings: ['accessibility.'],
    changelog: [/voiceover|voice control|accessib/i, /reduce (motion|transparency)|increase contrast|differentiate without colou?r/i, /(largest|larger|accessibility) text|text sizes?|dynamic type/i, /keyboard alone|with the keyboard/i, /colou?r.?blind/i],
    dev: ['CONTRIBUTING.md#accessibility'],
  },
  'keyboard-shortcuts': {
    label: 'Menus and keyboard shortcuts',
    home: ['reference/keyboard-shortcuts'],
    code: [ui('Commands/{VelaCommandCatalog,VelaCommands,AlternateShortcuts}.swift'), ui('Foundation/{SheetKeys,KeyHolderView}.swift')],
    settings: [],
    changelog: [/keyboard shortcuts?|\bshortcuts? (for|to)\b/i, /[⌘⌥⌃⇧]/, /\bmenus?\b|menu bar/i, /\bkeyboard\b/i],
  },
  'siri-shortcuts': {
    label: 'Siri, Shortcuts and Spotlight',
    home: ['guide/siri-shortcuts'],
    code: [
      kit('VelaIntents/{Entities,Integration,Intents,Siri,Snippets}/**'),
      kit('VelaIntents/VelaIntentsPackage.swift'),
      core('{AppModel+Intents,SavedMessages}.swift'),
      ui('Settings/Integrations/SiriShortcutsRows.swift'),
      'Vela/VelaShortcuts.swift',
    ],
    settings: ['intelligence.spotlight'],
    changelog: [/\bsiri\b/i, /shortcuts (app|actions?)|app shortcuts|\bshortcuts\b actions?/i, /spotlight/i, /app intents?/i],
  },
  automation: {
    label: 'vela:// links, IRC links and AppleScript',
    home: ['guide/automation'],
    code: [kit('VelaIntents/Automation/**'), ui('Automation/**'), core('Discovery/{IRCLink,JoinLink}.swift'), 'Vela/Vela.sdef'],
    settings: [],
    changelog: [/vela:\/\/|\blinks?\b to (a )?channel|channel links?/i, /irc:\/\/|ircs:\/\/|irc links?/i, /applescript|\bscripts?\b|osascript/i, /universal links?/i],
    dev: ['docs/ARCHITECTURE.md#how-a-link-is-followed', 'CONTRIBUTING.md#checking-links-and-the-applescript-dictionary', 'CONTRIBUTING.md#working-across-vela-and-the-extensions'],
  },
  integrations: {
    label: 'Integrations, Alfred and Raycast',
    home: ['guide/integrations', 'guide/alfred-and-raycast'],
    code: [ui('Settings/Integrations/{IntegrationCard,Integrations,IntegrationsPane}.swift'), ui('Commands/IntegrationCommands.swift'), 'Vela/Integrations/**', 'integrations/**'],
    settings: [],
    changelog: [/integrations?/i, /\balfred\b|\braycast\b/i],
    dev: ['docs/RELEASING.md#the-alfred-workflow', 'CONTRIBUTING.md#working-across-vela-and-the-extensions'],
  },
  ircv3: {
    label: 'IRCv3 support',
    home: ['reference/ircv3'],
    code: [kit('VelaIRC/{CapNegotiator,IRCMessage,ISupport}.swift'), core('NetworkSession+{CatchUp,ReadMarkers}.swift')],
    settings: [],
    changelog: [/ircv3|\bcap(abilit(y|ies))?\b|message tags?/i, /chathistory|draft\/|server-time|account-tag|extended-join|away-notify|labeled-response|batch/i],
  },
  privacy: {
    label: 'Privacy',
    home: ['help/privacy'],
    code: ['Vela/PrivacyInfo.xcprivacy', 'Vela/{Info.plist,Vela.entitlements,Vela-Dev.entitlements,Vela-Local.entitlements}', 'Vela-iOS/{Info.plist,Vela-iOS.entitlements}'],
    settings: [],
    changelog: [/privacy|private by design|tracking|telemetry/i, /\bpermissions?\b/i, /what (vela|it) (sends|fetches|connects)/i],
    dev: ['AGENTS.md#what-vela-is'],
  },
}

/**
 * Pages in guide/, customize/ and help/ that belong to no feature: about
 * Vela as a whole. Every other page there is a feature's home or covers one.
 */
export const GENERAL_PAGES = ['help/license']

/**
 * App code that no user doc is about: the app's plumbing, demo mode, Vela
 * Dev's tools and the benchmarks. `npm run impact` lists it apart from the
 * files in no feature, and features.test.ts counts a module or VelaUI
 * folder these claim as claimed.
 */
export const INTERNAL = [
  ui('DevTools/**'),
  ui('Notices/**'),
  ui('Components/{NoticeCapsule,ThemedScroller}.swift'),
  ui('Resources/DemoMedia/**'),
  ui('Foundation/{Beep,DemoArguments,DemoMedia,DemoMoon,MemoryPressure,PickedFiles,Platform,ScrollBenchmark,ScrollBenchmarkMedia,ScrollBenchmarkTouch,SnapshotSupport,UIState}.swift'),
  core('{VelaCore,AppModel,Models,PendingWork,BufferScopeList,WindowNotices,DemoClock,DemoContent,DemoContent+Busy,DemoScratch,DevSimulator,ScrollBenchmarkContent}.swift'),
  store('{AppPaths,FileSupport,LaunchRecord}.swift'),
  kit('VelaFoundation/{DeviceWords,EditDistance}.swift'),
]

/**
 * Files that are neither a feature's code nor docs: tests, builds, CI,
 * tooling and design sources. `npm run impact` leaves them out.
 */
export const IGNORED = [
  'Packages/VelaKit/Tests/**',
  'Packages/VelaKit/{Package.swift,Package.resolved,.swiftpm/**}',
  'Vela-iOSUITests/**',
  'Vela-macOSUITests/**',
  'Vela.xcodeproj/**',
  '**/*.xcassets/**',
  'Config/**',
  '.github/**',
  'scripts/**',
  'benchmarks/**',
  // velairc.app's short links, a Cloudflare Worker with its own README.
  'links/**',
  'design/**',
  'schemas/**',
  '**/.gitignore',
  '.editorconfig',
  '.gitattributes',
  'LICENSE',
  'THIRD_PARTY_NOTICES.md',
]

/** Docs, which a change updates rather than needs: the site, the developer docs and the READMEs. */
export const DOCS = ['website/**', 'docs/**', '*.md', 'Packages/VelaKit/AGENTS.md']

/** A glob as a regular expression: `**` any depth, `*` within a folder, `{a,b}` either (one level of braces). */
export function globToRegExp(glob) {
  let re = ''
  for (let i = 0; i < glob.length; i++) {
    const c = glob[i]
    if (c === '*' && glob[i + 1] === '*') {
      // `**/` is any number of folders, none included; a final `**` is anything.
      if (glob[i + 2] === '/') {
        re += '(?:.*/)?'
        i += 2
      } else {
        re += '.*'
        i += 1
      }
    } else if (c === '*') {
      re += '[^/]*'
    } else if (c === '{') {
      const end = glob.indexOf('}', i)
      re += `(?:${glob.slice(i + 1, end).split(',').map((part) => globToRegExp(part).source.slice(1, -1)).join('|')})`
      i = end
    } else {
      re += c.replace(/[.+^$()|[\]\\?]/g, '\\$&')
    }
  }
  return new RegExp(`^${re}$`)
}

const compiled = new Map()
/** Whether a path matches any of the globs. */
export function matchesAny(path, globs) {
  return globs.some((glob) => {
    if (!compiled.has(glob)) compiled.set(glob, globToRegExp(glob))
    return compiled.get(glob).test(path)
  })
}

/** The features a file (a path from the repository root) is code of. */
export function featuresForFile(file) {
  return Object.entries(FEATURES)
    .filter(([, feature]) => matchesAny(file, feature.code))
    .map(([id]) => id)
}

/** The features a settings.json key belongs to, by their `settings` prefixes. */
export function featuresForSetting(key) {
  return Object.entries(FEATURES)
    .filter(([, feature]) => feature.settings.some((prefix) => key === prefix || key.startsWith(prefix)))
    .map(([id]) => id)
}

/** The features a CHANGELOG.md lead ("Tiles: several conversations at once.") names. */
export function featuresForLead(lead) {
  return Object.entries(FEATURES)
    .filter(([, feature]) => feature.changelog.some((pattern) => pattern.test(lead)))
    .map(([id]) => id)
}

/** The ids a page's `covers` frontmatter names: a list, one id, or nothing. */
export function coversValues(covers) {
  if (covers === undefined || covers === null) return []
  return (Array.isArray(covers) ? covers : [covers]).map(String)
}

/** The ids in a page's `covers` that aren't features. */
export function unknownCovers(covers) {
  return coversValues(covers).filter((id) => !Object.hasOwn(FEATURES, id))
}

/**
 * The features a page covers: those it's a home of, and those its `covers`
 * frontmatter names.
 *
 * @param {string} page  The page's path under website/, no extension ("guide/tiles").
 * @param {unknown} covers  Its `covers` frontmatter.
 */
export function featuresForPage(page, covers) {
  const homes = Object.entries(FEATURES)
    .filter(([, feature]) => feature.home.includes(page))
    .map(([id]) => id)
  return [...new Set([...homes, ...coversValues(covers)])]
}

/**
 * Throws, for the build, when a page's `covers` names a feature that isn't
 * in the map, with the ids it could be.
 */
export function checkPageCovers(frontmatter, file) {
  const unknown = unknownCovers(frontmatter?.covers)
  if (unknown.length) {
    throw new Error(`${file}: covers: ${unknown.map((id) => `"${id}"`).join(', ')} isn't a feature in website/scripts/features.mjs. Use one of: ${Object.keys(FEATURES).join(', ')}`)
  }
}
