import OpenBrowserCore
import Foundation
import Testing

/// New link groups can keep the favicon or get a topic emoji. Regular groups get one suggestion at two sites.
struct GroupEmojiTests {
    /// A sidebar the tests change between the watch's looks: Pinned and Today, and the groups in them.
    struct Sidebar {
        var items: [UUID: SidebarItem] = [:]
        let space = UUID()
        let today: SidebarItem
        let pinned: SidebarItem

        init() {
            today = SidebarItem.container(.today(spaceID: space))
            pinned = SidebarItem.container(.pinned(spaceID: space))
            items[today.id] = today
            items[pinned.id] = pinned
        }

        func item(_ id: UUID) -> SidebarItem? { items[id] }
        var groups: [SidebarItem] {
            (items[pinned.id]!.children + items[today.id]!.children).compactMap { items[$0] }.filter(\.isFolder)
        }

        mutating func group(_ name: String, _ urls: [String], pinned inPinned: Bool = false,
                            change: (inout SidebarItem) -> Void = { _ in }) -> UUID {
            let parent = inPinned ? pinned.id : today.id
            var g = SidebarItem.folder(name, parent: parent)
            change(&g)
            items[g.id] = g
            items[parent]!.children.append(g.id)
            for url in urls { _ = add(url, to: g.id) }
            return g.id
        }

        @discardableResult
        mutating func add(_ url: String, title: String = "", to parent: UUID) -> UUID {
            let t = SidebarItem.tab(url, title: title, parent: parent)
            items[t.id] = t
            items[parent]!.children.append(t.id)
            return t.id
        }

        mutating func remove(_ id: UUID) {
            guard let p = items[id]?.parentID else { return }
            items[p]!.children.removeAll { $0 == id }
            items[id] = nil
        }

        mutating func move(_ id: UUID, to parent: UUID) {
            guard var it = items[id], let from = it.parentID else { return }
            items[from]!.children.removeAll { $0 == id }
            it.parentID = parent
            items[id] = it
            items[parent]!.children.append(id)
        }
    }

    @Test func theSwitchStartsOnForFreshProfilesOnly() throws {
        #expect(AppSettings().groupEmoji)
        #expect(!(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))).groupEmoji)
        for value in [true, false] {
            var settings = AppSettings()
            settings.groupEmoji = value
            #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).groupEmoji == value)
        }
    }

    /// OpenBrowser asks only on cards, with the switch on and Apple Intelligence available, for a group in Today that is not a
    /// Tidy Tabs group or a live folder, has no icon, holds tabs from two or more sites and was not asked
    /// about before. A pinned folder is no new tab group, so it gets none, though it shows its first tab's logo on cards.
    @Test func asksOnlyWhenEveryConditionHolds() {
        var s = Sidebar()
        let trip = s.group("Trip", [])
        let work = s.group("Work", [], pinned: true)
        let group = s.item(trip)!
        func asks(_ g: SidebarItem = group, sites: Int = 2, cards: Bool = true, enabled: Bool = true, available: Bool = true,
                  askedBefore: Bool = false) -> Bool {
            GroupEmoji.asks(g, item: s.item, sites: sites, cards: cards, enabled: enabled, available: available,
                            askedBefore: askedBefore)
        }
        #expect(asks())
        #expect(asks(sites: 5))
        #expect(!asks(sites: 1), "one site: the first tab's logo")
        #expect(!asks(sites: 0))
        #expect(!asks(cards: false), "only on Open folders on cards")
        #expect(!asks(enabled: false), "the switch is off")
        #expect(!asks(available: false), "without Apple Intelligence, the first tab's logo")
        #expect(!asks(askedBefore: true), "once")
        var link = group
        link.linkGroup = true
        #expect(asks(link), "mixed-site ⌘-click groups get an emoji")
        #expect(asks(link, sites: 1), "the model can pick an emoji even for one site")
        link.groupShowsFolder = true
        #expect(!asks(link), "a manually chosen folder wins")
        var picked = group
        picked.groupIconKey = "custom-emoji-trip"
        #expect(!asks(picked), "a picked icon stays")
        var live = group
        live.liveFolder = LiveFolderData()
        #expect(!asks(live), "a live folder keeps its glyph")
        #expect(!asks(SidebarItem.tabGroup("Reading", parent: s.today.id)), "a Tidy Tabs group has no Change Icon…")
        #expect(!asks(s.item(work)!), "a pinned folder is no new tab group")
        #expect(!asks(SidebarItem.tab("https://a.example/", parent: s.today.id)))
    }

    /// The emoji rule counts sites as the color rule does (`GroupAutoColor.sites`): the hosts of a group's web pages,
    /// "www." and case dropped, in a split and a group inside it too. A tab with no page, or an address that is not a
    /// web page, adds none.
    @Test func sitesAreTheHostsOfTheGroupsPages() {
        var s = Sidebar()
        let trip = s.group("Trip", ["https://en.wikipedia.org/wiki/Rome", "https://EN.Wikipedia.org/wiki/Florence"])
        #expect(GroupAutoColor.sites(of: s.item(trip)!, item: s.item) == ["en.wikipedia.org"])
        s.add("https://www.booking.com/hotel", to: trip)
        s.add("https://booking.com/flights", to: trip)
        s.add("", to: trip)
        s.add("about:blank", to: trip)
        s.add("file:///Users/someone/notes.txt", to: trip)
        s.add("openbrowser://easel/0", to: trip)
        #expect(GroupAutoColor.sites(of: s.item(trip)!, item: s.item) == ["en.wikipedia.org", "booking.com"])
        var split = SidebarItem.split(parent: trip)
        let pane = SidebarItem.tab("https://maps.example/rome", parent: split.id)
        split.children = [pane.id]
        s.items[split.id] = split
        s.items[pane.id] = pane
        s.items[trip]!.children.append(split.id)
        var inner = SidebarItem.folder("Food", parent: trip)
        let food = SidebarItem.tab("https://food.example/pasta", parent: inner.id)
        inner.children = [food.id]
        s.items[inner.id] = inner
        s.items[food.id] = food
        s.items[trip]!.children.append(inner.id)
        #expect(GroupAutoColor.sites(of: s.item(trip)!, item: s.item) == ["en.wikipedia.org", "booking.com", "maps.example", "food.example"])
    }

    /// The model gets the titles of the group's tabs and nothing else: no address, no host. Each title is one line, the
    /// name a person gave a tab first; a tab with no page or no title yet gives none. At most 20, each cut to 100
    /// characters.
    @Test func theModelGetsOnlyTheTabTitles() {
        var s = Sidebar()
        let trip = s.group("Trip", [])
        s.add("https://en.wikipedia.org/wiki/Rome?token=secret", title: "Rome - Wikipedia", to: trip)
        s.add("https://www.booking.com/hotels", title: "Hotels in\nRome |\tBooking.com", to: trip)
        let renamed = s.add("https://hotel.example/rooms", title: "Rooms - Hotel Example", to: trip)
        s.items[renamed]!.title = "My hotel"
        s.add("", to: trip)
        s.add("https://maps.example/rome", to: trip)
        let titles = GroupEmoji.titles(of: s.item(trip)!, item: s.item)
        #expect(titles == ["Rome - Wikipedia", "Hotels in Rome | Booking.com", "My hotel"])
        let prompt = GroupEmoji.prompt(titles: titles)
        #expect(prompt == "Tab titles:\n- Rome - Wikipedia\n- Hotels in Rome | Booking.com\n- My hotel")
        for leak in ["wikipedia.org", "secret", "booking.com/", "hotel.example", "maps.example", "Rooms"] {
            #expect(!prompt.contains(leak), "\(leak) is not a tab title")
        }
        #expect(!GroupEmoji.instructions.isEmpty)

        let many = s.group("Many", [])
        for i in 1...25 { s.add("https://site\(i).example/", title: "Page \(i) " + String(repeating: "x", count: 150), to: many) }
        let cut = GroupEmoji.titles(of: s.item(many)!, item: s.item)
        #expect(cut.count == GroupAutoColor.maximumTitles)
        #expect(cut.allSatisfy { $0.count == GroupAutoColor.titleLength })
        #expect(cut.first?.hasPrefix("Page 1 ") == true && cut.last?.hasPrefix("Page 20 ") == true)
    }

    @Test func linkIconPromptProvidesTheFirstSiteAndBoundedTitlesWithoutURLs() {
        var s = Sidebar()
        let id = s.group("Group 1", []) { $0.linkGroup = true }
        s.add("https://www.github.com/repo?token=secret", title: "Review\npull requests", to: id)
        s.add("https://docs.example/secret", title: "Review checklist", to: id)
        s.add("https://github.com/secret", title: "https://github.com/secret", to: id)
        let group = s.items[id]!
        let site = GroupEmoji.faviconSite(of: group, item: s.item)
        let titles = GroupEmoji.titles(of: group, item: s.item)
        let prompt = GroupEmoji.prompt(titles: titles, faviconSite: site)
        #expect(site == "github.com")
        #expect(prompt.contains("Current favicon: github.com"))
        #expect(titles == ["Review pull requests (github.com)", "Review checklist (docs.example)"])
        #expect(!prompt.contains("secret"))
        #expect(GroupEmoji.linkChoice(keepFavicon: true, emoji: "🧭") == .favicon)
        #expect(GroupEmoji.linkChoice(keepFavicon: false, emoji: "🧭") == .emoji("🧭"))
        #expect(GroupEmoji.linkChoice(keepFavicon: false, emoji: "Compass") == .favicon)
    }

    @Test func linkGroupsGetOneIconDecisionRegardlessOfSiteCount() {
        var s = Sidebar()
        var watch = GroupEmoji.Watch()
        func look() -> [UUID] {
            watch.groupsToAsk(s.groups, item: s.item, cards: true, enabled: true, available: true)
        }
        _ = s.group("Restored", ["https://a.example/", "https://b.example/"]) { $0.linkGroup = true }
        #expect(look() == [], "do not ask again for a restored group")
        let id = s.group("New", ["https://a.example/", "https://www.a.example/x"]) { $0.linkGroup = true }
        #expect(look() == [id], "even a single site can use a topic emoji")
        let next = s.add("https://result.example/", to: id)
        #expect(look() == [], "a favicon decision survives a second site")
        s.remove(next)
        #expect(look() == [], "closing a tab does not trigger a new decision")
        let mixed = s.group("Search", ["https://a.example/", "https://result.example/"]) { $0.linkGroup = true }
        #expect(look() == [mixed])
        s.items[mixed]!.groupIconKey = GroupEmoji.linkEmojiPrefix + "generated"
        s.remove(s.items[mixed]!.children.last!)
        #expect(look() == [])
        #expect(!GroupEmoji.restoreLogo(s.items[mixed]!, enabled: true), "a site change keeps the chosen emoji")
        #expect(GroupEmoji.restoreLogo(s.items[mixed]!, enabled: false))
        s.items[mixed]!.groupIconKey = "custom-emoji-manual"
        #expect(!GroupEmoji.restoreLogo(s.items[mixed]!, enabled: false))
    }

    /// The watch asks about a regular group once, when it first holds tabs from two or more sites. Its first look only takes note:
    /// a group that holds two sites already is not new. Tabs that join or leave later ask nothing more, nor does a group
    /// with a picked icon once its icon is removed. A pinned folder let go in Today is a new group there. While cards,
    /// the switch or Apple Intelligence is off, nothing is asked, and the first look after that only takes note again.
    @Test func aGroupIsAskedAboutOnceWhenItFirstHoldsTwoSites() {
        var s = Sidebar()
        var watch = GroupEmoji.Watch()
        func look(cards: Bool = true, enabled: Bool = true, available: Bool = true) -> [UUID] {
            watch.groupsToAsk(s.groups, item: s.item, cards: cards, enabled: enabled, available: available)
        }
        let old = s.group("Old", ["https://wiki.example/a", "https://news.example/b"])
        let trip = s.group("Trip", ["https://wiki.example/rome"])
        #expect(look() == [], "the first look takes note: Old holds two sites already, and Trip one")

        s.add("https://wiki.example/florence", to: trip)
        #expect(look() == [], "two tabs of one site")
        let hotel = s.add("https://booking.example/hotel", to: trip)
        #expect(look() == [trip], "Trip now holds two sites")
        #expect(look() == [], "once")
        let maps = s.add("https://maps.example/rome", to: trip)
        #expect(look() == [], "a third site changes nothing")
        s.remove(hotel)
        s.remove(maps)
        #expect(look() == [], "back to one site")
        s.add("https://booking.example/hotel", to: trip)
        #expect(look() == [], "back to two sites: asked before")
        #expect(!look().contains(old))

        let fresh = s.group("Fresh", ["https://a.example/", "https://b.example/"])
        #expect(look() == [fresh], "a group made with two sites is new")

        let link = s.group("Group 1", ["https://search.example/"]) { $0.linkGroup = true }
        s.add("https://result.example/", to: link)
        #expect(look() == [link], "a mixed-site ⌘-click group")
        s.items[link]!.linkGroup = nil
        #expect(look() == [], "renaming it does not ask twice")

        let work = s.group("Work", ["https://a.example/", "https://b.example/"], pinned: true)
        #expect(look() == [], "a pinned folder")
        s.move(work, to: s.today.id)
        #expect(look() == [work], "let go in Today with two sites, it is a new group there")

        let picked = s.group("Picked", ["https://a.example/"]) { $0.groupIconKey = "custom-emoji-picked" }
        s.add("https://b.example/", to: picked)
        #expect(look() == [], "a picked icon")
        s.items[picked]!.groupIconKey = nil
        #expect(look() == [], "its icon removed later: it held two sites before")

        let quiet = s.group("Quiet", ["https://a.example/"])
        let late = s.group("Late", ["https://a.example/"])
        s.add("https://b.example/", to: quiet)
        #expect(look(enabled: false) == [], "the switch is off")
        s.add("https://b.example/", to: late)
        #expect(look(available: false) == [], "Apple Intelligence is off")
        #expect(look(cards: false) == [], "cards are off")
        #expect(look() == [], "on again, the first look takes note: Quiet and Late are not new")

        let after = s.group("After", ["https://a.example/"])
        #expect(look() == [])
        s.add("https://b.example/", to: after)
        #expect(look() == [after], "and the watch acts again")
    }

    /// One emoji from the model's answer: the first emoji in it, a flag, a keycap or a sequence whole. No emoji, none.
    static let answers: [(String, String?)] = [
        ("🍝", "🍝"), (" 🇮🇹\n", "🇮🇹"), ("👩‍💻 Coding", "👩‍💻"), ("Trip ✈️", "✈️"), ("1️⃣", "1️⃣"), ("Room 101 🛏️", "🛏️"),
        ("Pasta", nil), ("1", nil), ("©", nil), ("", nil),
    ]

    @Test(arguments: answers)
    func theAnswerGivesOneEmoji(answer: String, emoji: String?) {
        #expect(GroupEmoji.emoji(in: answer) == emoji)
    }
}
