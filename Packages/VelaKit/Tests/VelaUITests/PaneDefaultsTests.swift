// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaStore
@testable import VelaUI

/// How the wide layouts share the window (`PaneDefaults`): making room for
/// the conversation, the member list starts hidden where it doesn't fit
/// beside the sidebar and a readable conversation, and shown there, the
/// sidebar steps back; what someone chose wins; and at the accessibility
/// text sizes on iPad a hidden list's room goes to the sidebar.
@MainActor
@Suite("Pane defaults")
struct PaneDefaultsTests {
    // MARK: A readable conversation

    @Test func aReadableConversationGrowsWithItsText() {
        #expect(PaneDefaults.readableWidth(fontSize: 13) == 300, "the Mac's default text")
        #expect(PaneDefaults.readableWidth(fontSize: 16) == 369, "iPad's default text")
        #expect(PaneDefaults.readableWidth(fontSize: 26) == 600)
        #expect(PaneDefaults.readableWidth(fontSize: 10) == 300, "never narrower than at 13 points")
    }

    /// iPad's panes at its default text size (16 points): a 200-point
    /// sidebar and a 170-point member list, with their edges.
    private func panes(
        window: Double?, sidebar: Double = 201, canStepBack: Bool = true, memberList: Double = 171,
        fontSize: Double = 16, chosen: Bool? = nil, makesRoom: Bool = true, isChannel: Bool = true
    ) -> WidePanes {
        PaneDefaults.panes(
            window: window, sidebar: sidebar, sidebarCanStepBack: canStepBack, memberList: memberList,
            fontSize: fontSize, chosen: chosen, makesRoom: makesRoom, isChannel: isChannel
        )
    }

    // MARK: Vela's pick for the window's size

    /// Vela 2.7's Medium pick: the sidebar at its rail whenever the list
    /// shows, room or not, the list's room the rail's.
    @Test func theRailByTheMembersStepsBackWheneverTheListShows() {
        // A 900-point iPad window: 201 + 369 + 171 fits, so no step back
        // making room; Vela's pick steps back anyway.
        #expect(!panes(window: 900).sidebarStepsBack)
        let rail = PaneDefaults.panes(
            window: 900, sidebar: 201, sidebarCanStepBack: true, rail: 64, memberList: 171,
            fontSize: 16, chosen: nil, makesRoom: true, isChannel: true, pick: .railByMembers
        )
        #expect(rail.showsMembers && rail.sidebarStepsBack)
        // 680: no room beside the whole sidebar (741), room beside the rail
        // (604): the list shows, and the sidebar is at its rail.
        let narrow = PaneDefaults.panes(
            window: 680, sidebar: 201, sidebarCanStepBack: true, rail: 64, memberList: 171,
            fontSize: 16, chosen: nil, makesRoom: true, isChannel: true, pick: .railByMembers
        )
        #expect(narrow.hasRoom && narrow.showsMembers && narrow.sidebarStepsBack)
        // Keep Both on the Mac (not making room): the list shows, and so
        // the rail.
        let mac = PaneDefaults.panes(
            window: 1100, sidebar: 201, sidebarCanStepBack: true, rail: 56, memberList: 171,
            fontSize: 13, chosen: nil, makesRoom: false, isChannel: true, pick: .railByMembers
        )
        #expect(mac.showsMembers && mac.sidebarStepsBack)
        // Hidden, or in a private conversation, the sidebar stays.
        for hidden in [
            PaneDefaults.panes(window: 900, sidebar: 201, sidebarCanStepBack: true, rail: 64, memberList: 171,
                               fontSize: 16, chosen: false, makesRoom: true, isChannel: true, pick: .railByMembers),
            PaneDefaults.panes(window: 900, sidebar: 201, sidebarCanStepBack: true, rail: 64, memberList: 171,
                               fontSize: 16, chosen: true, makesRoom: true, isChannel: false, pick: .railByMembers),
        ] {
            #expect(!hidden.sidebarStepsBack)
        }
        // A collapsed rail is already a rail.
        let collapsed = PaneDefaults.panes(
            window: 900, sidebar: 64, sidebarCanStepBack: false, rail: 64, memberList: 171,
            fontSize: 16, chosen: nil, makesRoom: true, isChannel: true, pick: .railByMembers
        )
        #expect(collapsed.showsMembers && !collapsed.sidebarStepsBack)
    }

    /// Which pick a window gets: by its width, in the Sidebar layout, with
    /// panels where there are panels; the person's own whenNoRoom wins over
    /// the rail; a window layout chosen for the size wins over everything.
    @Test func thePickForEachSize() {
        func pick(
            _ size: WindowSize?, _ navigation: NavigationStyle = .sidebar, chosen: SizeChoices<PresetChoice> = .init(),
            whenNoRoomSet: Bool = false, hasPanels: Bool
        ) -> PanePick {
            PaneDefaults.pick(at: size, navigation: navigation, chosen: chosen, whenNoRoomSet: whenNoRoomSet, hasPanels: hasPanels)
        }
        let narrow = WindowSize(width: .narrow), medium = WindowSize(width: .medium), wide = WindowSize(width: .wide)
        // The Mac: the rail at Narrow and Medium, no panels.
        #expect(pick(narrow, hasPanels: false) == .railByMembers)
        #expect(pick(medium, hasPanels: false) == .railByMembers)
        #expect(pick(wide, hasPanels: false) == .own)
        #expect(pick(WindowSize(width: .wide, isShort: true), hasPanels: false) == .own, "Short changes no panes")
        // iPhone and iPad: panels at Narrow.
        #expect(pick(narrow, hasPanels: true) == .panels)
        #expect(pick(medium, hasPanels: true) == .railByMembers)
        #expect(pick(WindowSize(width: .medium, isShort: true), hasPanels: true) == .railByMembers, "a Pro Max sideways")
        // Not measured, or off.
        #expect(pick(nil, hasPanels: false) == .own)
        // Tabs and Focus have no sidebar to step back.
        #expect(pick(medium, .tabs, hasPanels: false) == .own)
        #expect(pick(narrow, .focus, hasPanels: true) == .own)
        // Keep Both Lists Open, or Make Room, set by the person: the rail
        // gives way, the panels don't.
        #expect(pick(medium, whenNoRoomSet: true, hasPanels: false) == .own)
        #expect(pick(narrow, whenNoRoomSet: true, hasPanels: false) == .own)
        #expect(pick(narrow, whenNoRoomSet: true, hasPanels: true) == .panels)
        // A window layout chosen for the size.
        guard let sidebar = PresetChoice.named("sidebar", on: .windowLayout) else { Issue.record("no Sidebar"); return }
        #expect(pick(medium, chosen: SizeChoices(medium: sidebar), hasPanels: false) == .own)
        #expect(pick(narrow, chosen: SizeChoices(narrow: sidebar), hasPanels: true) == .own)
        #expect(pick(narrow, chosen: SizeChoices(medium: sidebar), hasPanels: true) == .panels, "only that size's")
    }

    /// The default `navigation.whenNoRoom` doesn't count as the person's.
    @Test func theSettingsStoresPickFollowsWhetherWhenNoRoomIsSet() {
        let settings = Self.settings()
        let medium = WindowSize(width: .medium)
        #expect(settings.panePick(at: medium, navigation: .sidebar, chosen: .init()) == .railByMembers)
        settings[.navigationWhenNoRoom] = .keepBoth
        #expect(settings.panePick(at: medium, navigation: .sidebar, chosen: .init()) == .own)
        settings.reset(.navigationWhenNoRoom)
        #expect(settings.panePick(at: medium, navigation: .sidebar, chosen: .init()) == .railByMembers)
    }

    @Test func whereEverythingFitsNothingStepsBack() {
        // 201 + 369 + 171 = 741 points: a 13-inch iPad's full screen has
        // room, held either way.
        for window in [741.0, 1032, 1376] {
            let fits = panes(window: window)
            #expect(fits.hasRoom)
            #expect(fits.memberListShown && fits.showsMembers)
            #expect(!fits.sidebarStepsBack)
        }
        // Before the window is measured, as if there's room.
        #expect(panes(window: nil) == WidePanes())
    }

    @Test func withNoRoomAndNoChoiceTheMemberListStartsHidden() {
        let narrow = panes(window: 700)
        #expect(!narrow.hasRoom)
        #expect(!narrow.memberListShown && !narrow.showsMembers)
        #expect(!narrow.sidebarStepsBack, "nothing to step back for")
    }

    @Test func aMemberListShownWhereThereIsNoRoomStepsTheSidebarBack() {
        let shown = panes(window: 700, chosen: true)
        #expect(shown.showsMembers)
        #expect(shown.sidebarStepsBack)
        // In a private conversation there's no list, so no step back.
        let query = panes(window: 700, chosen: true, isChannel: false)
        #expect(query.memberListShown && !query.showsMembers)
        #expect(!query.sidebarStepsBack)
    }

    @Test func aSavedChoiceWinsAtEveryWidth() {
        for window in [500.0, 700, 1376] {
            #expect(panes(window: window, chosen: true).showsMembers)
            #expect(!panes(window: window, chosen: false).showsMembers)
            #expect(!panes(window: window, chosen: false).sidebarStepsBack)
        }
        // With room, a list shown leaves the sidebar where it is.
        #expect(!panes(window: 1376, chosen: true).sidebarStepsBack)
    }

    @Test func aDraggedSidebarCountsAsItsWidth() {
        // 701 points: room for a sidebar dragged to 161, not for 200.
        #expect(panes(window: 701, sidebar: 161).hasRoom)
        #expect(!panes(window: 701, sidebar: 201).hasRoom)
        // And a narrower member list.
        #expect(panes(window: 700, memberList: 130).hasRoom)
    }

    @Test func theLargestTextSizesLeaveNoRoomOnAnyIPad() {
        // iPad's largest text: chat text about 50 points, so 1,154 points
        // for the conversation, with 372 for the two lists: more than a
        // 13-inch iPad on its side.
        #expect(PaneDefaults.readableWidth(fontSize: 50) == 1154)
        #expect(!panes(window: 1376, fontSize: 50).hasRoom)
        #expect(!panes(window: 1376, fontSize: 50).memberListShown)
        #expect(panes(window: 1376, fontSize: 50, chosen: true).sidebarStepsBack)
    }

    @Test func keepBothOpenLeavesBothListsWhereTheyAre() {
        for window in [500.0, 700, 1376] {
            let keep = panes(window: window, makesRoom: false)
            #expect(keep.memberListShown && keep.showsMembers, "shown, as ever")
            #expect(!keep.sidebarStepsBack, "the conversation narrows instead")
            #expect(!panes(window: window, chosen: false, makesRoom: false).showsMembers, "unless hidden")
        }
    }

    @Test func withoutASidebarToStepBackTheListOnlyStartsHidden() {
        // Tabs and Focus: no sidebar.
        let tabs = panes(window: 500, sidebar: 0, canStepBack: false)
        #expect(!tabs.memberListShown)
        let shown = panes(window: 500, sidebar: 0, canStepBack: false, chosen: true)
        #expect(shown.showsMembers && !shown.sidebarStepsBack)
        #expect(panes(window: 600, sidebar: 0, canStepBack: false).hasRoom, "369 + 171 fit in 600")
        // A collapsed sidebar is already a rail.
        let rail = panes(window: 500, sidebar: 64, canStepBack: false, chosen: true)
        #expect(rail.showsMembers && !rail.sidebarStepsBack)
    }

    // MARK: The setting

    @Test func theSettingHasTwoChoicesAndTheMacKeepsBothByDefault() {
        #expect(WhenNoRoom.allCases == [.makeRoom, .keepBoth])
        #if os(macOS)
        #expect(SettingKey<WhenNoRoom>.navigationWhenNoRoom.defaultValue == .keepBoth, "nothing changes on the Mac")
        #else
        #expect(SettingKey<WhenNoRoom>.navigationWhenNoRoom.defaultValue == .makeRoom, "iPad makes room")
        #endif
        let settings = Self.settings()
        #if os(macOS)
        #expect(!settings.makesRoomForConversation)
        #endif
        settings[.navigationWhenNoRoom] = .makeRoom
        #expect(settings.makesRoomForConversation, "the Mac makes room once chosen")
        settings[.navigationWhenNoRoom] = .keepBoth
        #expect(!settings.makesRoomForConversation)
    }

    /// With the window sizes on, Vela decides until someone chooses: the
    /// Layout pane selects neither choice and says so, Search or Commands
    /// ticks neither, choosing the device's own default saves it (which a
    /// picker showing it couldn't), and Reset Setting hands it back.
    @Test func nothingIsChosenUntilSomeoneChooses() throws {
        #expect(WindowSizeFeature.isActive)
        let settings = SettingsStore(fileURL: FileManager.default.temporaryDirectory.appending(path: "VelaNoRoom-\(UUID().uuidString).json"))
        let descriptor = try #require(SettingsCatalog.all.first { $0.key == "navigation.whenNoRoom" })
        #expect(NoRoomChoice.choice(in: settings) == nil, "neither choice selected")
        #expect(NoRoomChoice.detail(for: nil).hasPrefix("Vela decides by the window's size."))
        #expect(SettingCommands.current(of: descriptor, in: settings) == nil)

        let uiState = UIState()
        let command = try #require(VelaCommandCatalog.settingCommands(settings: settings, uiState: uiState).first { $0.id == "setting.navigation.whenNoRoom" })
        #expect(command.detail == nil, "no value beside the name")
        command.perform()
        guard case .actions(let actions) = uiState.commandPalette else {
            Issue.record("a choice opens its values")
            return
        }
        #expect(actions.items.count == 2)
        #expect(actions.items.allSatisfy { $0.isChecked == false }, "neither ticked")

        let ownDefault = try #require(actions.items.first { $0.id == "setting.navigation.whenNoRoom.\(WhenNoRoom.deviceDefault.rawValue)" })
        ownDefault.perform()
        #expect(settings.isSet(.navigationWhenNoRoom), "the device's default, saved")
        #expect(NoRoomChoice.choice(in: settings) == WhenNoRoom.deviceDefault)
        #expect(SettingCommands.current(of: descriptor, in: settings) == .string(WhenNoRoom.deviceDefault.rawValue))

        settings.reset(.navigationWhenNoRoom)
        #expect(NoRoomChoice.choice(in: settings) == nil, "Reset Setting hands it back to Vela")
    }

    @Test func theSettingIsNamedAsSettingsShowsIt() throws {
        let descriptor = try #require(SettingsCatalog.all.first { $0.key == "navigation.whenNoRoom" })
        #expect(descriptor.name == "When There's No Room for Both Lists")
        #expect(descriptor.settingsCategory == .layout)
        #expect(descriptor.enumValues == ["makeRoom", "keepBoth"])
        #expect(SettingsMetadata.enumLabel("makeRoom") == "Make Room for the Conversation")
        #expect(SettingsMetadata.enumLabel("keepBoth") == "Keep Both Open")
        // Kept on each device, as the layout is, unless sync's told otherwise.
        #expect(SyncGroup.group(forKey: "navigation.whenNoRoom") == .layout)
        #expect(SyncGroup.deviceOnlyByDefault.contains(.layout))
        #expect(SettingCommands.offers("navigation.whenNoRoom"), "in the command palette")
        // Marked for the Mac and iPad, and so left out of iPhone's palette.
        #expect(SettingCommands.macAndPad.contains("navigation.whenNoRoom"))
        for list in [SettingCommands.macOnly, SettingCommands.touchOnly, SettingCommands.padOnly] {
            #expect(list.isDisjoint(with: SettingCommands.macAndPad))
        }
    }

    @Test func theSettingsStoreDecidesFromTheWindow() {
        let settings = Self.settings()
        settings[.navigationWhenNoRoom] = .makeRoom
        // The Mac's 13-point text: 201 + 300 + 171 = 672 points.
        let narrow = settings.widePanes(navigation: .sidebar, fontSize: 13, window: 640, isChannel: true)
        #expect(!narrow.hasRoom && !narrow.showsMembers)
        #expect(settings.widePanes(navigation: .sidebar, fontSize: 13, window: 672, isChannel: true).showsMembers)
        settings.memberListShown = true
        #expect(settings.widePanes(navigation: .sidebar, fontSize: 13, window: 640, isChannel: true).sidebarStepsBack)
        // A sidebar dragged narrower makes room.
        settings[.sidebarWidth] = 160
        #expect(settings.widePanes(navigation: .sidebar, fontSize: 13, window: 640, isChannel: true).hasRoom)
        // Collapsed, it's a rail: nothing steps back.
        settings[.sidebarCollapsed] = true
        let rail = settings.widePanes(navigation: .sidebar, fontSize: 13, window: 520, isChannel: true)
        #expect(rail.showsMembers && !rail.sidebarStepsBack)
        // Tabs: no sidebar.
        #expect(settings.widePanes(navigation: .tabs, fontSize: 13, window: 471, isChannel: true).hasRoom)
        // Keep Both Open: as ever.
        settings[.navigationWhenNoRoom] = .keepBoth
        settings[.sidebarCollapsed] = false
        let keep = settings.widePanes(navigation: .sidebar, fontSize: 13, window: 640, isChannel: true)
        #expect(keep.showsMembers && !keep.sidebarStepsBack)
    }

    /// Showing or hiding the list records the choice, even the default's
    /// value, so it holds at another width; and the list follows the
    /// window's room (`PaneRoom`) until then.
    @Test func showingOrHidingTheListIsRemembered() {
        let settings = Self.settings()
        let room = PaneRoom.shared.membersHaveRoom
        defer { PaneRoom.shared.membersHaveRoom = room }
        #expect(!settings.isSet(.memberListVisible))
        PaneRoom.shared.membersHaveRoom = false
        settings[.navigationWhenNoRoom] = .keepBoth
        #expect(settings.memberListShown, "keeping both, shown without room")
        settings[.navigationWhenNoRoom] = .makeRoom
        #expect(!settings.memberListShown, "making room, hidden without room")
        PaneRoom.shared.membersHaveRoom = true
        #expect(settings.memberListShown, "and shown with it")
        settings.memberListShown.toggle()
        #expect(settings.isSet(.memberListVisible))
        #expect(!settings.memberListShown)
        settings.memberListShown = true
        #expect(settings.isSet(.memberListVisible), "the default's value, chosen")
        PaneRoom.shared.membersHaveRoom = false
        #expect(settings.memberListShown, "a list shown stays shown without room")
        // Bringing a stepped-back sidebar forward hides the list, saved.
        SidebarStepBack.bringForward(settings)
        #expect(settings.isSet(.memberListVisible) && !settings[.memberListVisible])
        // Keep Both Lists Open sets the setting.
        SidebarStepBack.keepBoth(settings)
        #expect(settings[.navigationWhenNoRoom] == .keepBoth)
    }

    // MARK: Room for names

    private func width(
        dragged: Double? = nil, memberListShown: Bool = false, roomForNames: Bool = true,
        window: Double? = 834, beside: Double = 0
    ) -> Double {
        PaneDefaults.sidebarWidth(
            dragged: dragged, standard: 200, memberListWidth: 170, memberListShown: memberListShown,
            roomForNames: roomForNames, windowWidth: window, beside: beside
        )
    }

    @Test func theSidebarTakesAHiddenListsRoomUpToItsShareOfTheWindow() {
        // An 11-inch iPad upright: 40% of 834 points.
        #expect(width(window: 834) == 334)
        // A 13-inch: the sidebar and the member list's widths together, up
        // to 360 points.
        #expect(width(window: 1032) == 360)
        // An iPad mini upright.
        #expect(width(window: 744) == 298)
        // Never narrower than it'd be anyway.
        #expect(width(window: 400) == 200)
        // The rail beside a network's channels counts toward the share.
        #expect(width(window: 834, beside: 60) == 274)
    }

    @Test func theSidebarKeepsItsWidthWhereNoRoomIsTaken() {
        // At other text sizes, on the Mac and on iPhone, and keeping both.
        #expect(width(roomForNames: false) == 200)
        // With the member list shown, there's no room to take.
        #expect(width(memberListShown: true) == 200)
        // Before the window is measured.
        #expect(width(window: nil) == 200)
    }

    @Test func aDraggedWidthWins() {
        #expect(width(dragged: 150) == 150)
        #expect(width(dragged: 150, roomForNames: false) == 150)
        let settings = Self.settings()
        // The Mac's sidebar keeps its width.
        #expect(settings.sidebarWidth(inWindow: 834) == 200)
        settings[.sidebarWidth] = 240
        #expect(settings.sidebarWidth(inWindow: 834) == 240)
    }

    private static func settings() -> SettingsStore {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "VelaPaneDefaults-\(UUID().uuidString)", directoryHint: .isDirectory)
            .appending(path: "settings.json")
        return SettingsStore(fileURL: url, watchForChanges: false)
    }
}
