import Foundation

var failed = 0, passed = 0
func check(_ ok: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
    if ok { passed += 1 } else { failed += 1; print("✗ \(name) \(detail())") }
}
let seoul = TimeZone(identifier: "Asia/Seoul")!
let dir = CommandLine.arguments[1]
var yaml: [Conf: String] = [:]
for c in ConfInfo.builtin.map(\.conf) { yaml[c] = try! String(contentsOfFile: "\(dir)/\(c.rawValue).yml", encoding: .utf8) }
let fmt = DateFormatter(); fmt.timeZone = seoul; fmt.locale = Locale(identifier: "en_US_POSIX"); fmt.dateFormat = "yyyy-MM-dd HH:mm"
func at(_ s: String) -> Date { When.parse(s, zone: "UTC+9")! }
let now = at("2026-12-24 15:00:00")
let eds = Schedule.build(yaml: yaml, now: now, local: seoul)
let all = Dictionary(uniqueKeysWithValues: eds.flatMap(\.milestones).map { ($0.id, $0) })  // Traps here if ids are duplicated
func expect(_ id: String, _ kst: String, _ c: Certainty = .confirmed) {
    let m = all[id]
    check(m.map { fmt.string(from: $0.date) } == kst && m?.certainty == c, id, "→ \(m.map { fmt.string(from: $0.date) } ?? "none") \(m?.certainty.rawValue ?? "")")
}

// Announced dates, in Korean time
expect("icml-2027-abstract", "2027-01-15 20:59"); expect("icml-2027-paper", "2027-01-23 20:59")
expect("icml-2027-decision", "2027-05-03 12:00")
expect("siggraph-2027-abstract", "2027-01-22 07:00"); expect("siggraph-2027-paper", "2027-01-29 07:00")
expect("siggraph-2027-rebuttal", "2027-03-16 07:00")
expect("iccv-2027-abstract", "2027-03-05 20:59"); expect("iccv-2027-paper", "2027-03-12 20:59")
expect("cvpr-2027-paper", "2026-11-17 20:59"); expect("cvpr-2027-rebuttal", "2027-02-02 20:59")
// Estimated editions
expect("neurips-2027-paper", "2027-05-06 20:59", .estimated); expect("siggraphasia-2027-paper", "2027-05-12 20:59", .estimated)
expect("aaai-2028-paper", "2027-07-28 20:59", .estimated); expect("iclr-2028-paper", "2027-09-25 20:59", .estimated)
expect("sgp-2027-paper", "2027-02-04 08:59", .estimated); expect("sgp-2027-paper-r2", "2027-04-15 08:59", .estimated)
expect("cvpr-2028-paper", "2027-11-16 20:59", .estimated); expect("eccv-2028-paper", "2028-03-03 07:00", .estimated)
check(all["icml-2028-paper"] == nil, "no estimate while a confirmed deadline is ahead")
for c in ConfInfo.builtin.map(\.conf) { check(eds.contains { $0.conf == c && $0.milestones.contains { $0.kind == .paper && $0.date > now } }, "\(c.name) has a next deadline") }
check(eds.first { $0.id == "siggraphasia-2027" }?.place.contains("Tokyo") == true, "SA27 keeps its venue")
check(all["sgp-2027-paper-r2"]?.label == "Paper Submission R2", "SGP round label")

// After time has passed
let later = Schedule.build(yaml: yaml, now: at("2027-02-01 00:00:00"), local: seoul).flatMap(\.milestones)
check(later.first { $0.id == "icml-2028-paper" }?.certainty == .estimated, "ICML next edition estimated after the deadline")
let far = Schedule.build(yaml: yaml, now: at("2030-01-01 00:00:00"), local: seoul)
for c in ConfInfo.builtin.map(\.conf) { check(far.contains { $0.conf == c && $0.milestones.contains { $0.kind == .paper && $0.date > at("2030-01-01 00:00:00") } }, "\(c.name) still estimated in 2030") }

// Confirmed remote dates replace estimates
var y2 = yaml
y2[.neurips]! += "\n    - year: 2027\n      id: nips27\n      link: https://neurips.cc/Conferences/2027\n      timeline:\n        - deadline: '2027-05-13 23:59:59'\n      timezone: AoE\n      date: December 2027\n      place: X\n"
let up = Schedule.build(yaml: y2, now: now, local: seoul)
let n27 = up.first { $0.id == "neurips-2027" }!
check(n27.milestones.count == 1 && n27.milestones[0].certainty == .confirmed, "confirmed dates remove estimates")
check(Schedule.changes(from: eds, to: up, now: now) == ["NeurIPS 2027 Paper Submission confirmed"], "changes detected", "\(Schedule.changes(from: eds, to: up, now: now))")
check(Schedule.changes(from: eds, to: eds, now: now).isEmpty, "no changes")

// User edits win
let ov = Schedule.build(yaml: y2, overrides: ["neurips-2027-paper": at("2027-05-20 00:00:00")], now: now, local: seoul).flatMap(\.milestones).first { $0.id == "neurips-2027-paper" }!
check(ov.certainty == .edited && ov.date == at("2027-05-20 00:00:00"), "user edit wins")

// Parser
check(When.offset("UTC-12") == -43200 && When.offset("AoE") == -43200 && When.offset("UTC+5:30") == 19800 && When.offset("UTC") == 0, "time zones")
check(When.parse("TBD", zone: "AoE") == nil && When.parse("2027-02-31 00:00:00", zone: "UTC") == nil && When.parse("", zone: "UTC") == nil, "invalid dates")
check(When.parseDay("2027-1-2 23:59:59", local: seoul) == at("2027-01-02 12:00:00") && When.parseDay("2027:01:22", local: seoul) == at("2027-01-22 12:00:00")
      && When.parseDay("TBD", local: seoul) == nil, "unusual day formats don't crash")
check(CCF.parse("<html>404: Not Found</html>").isEmpty, "HTML response rejected")
let odd = CCF.parse("  confs:\n    - year: 2027\n      timeline:\n        - deadline: '2027-01-01 00:00:00' # x\n          comment: 'a: b # c'\n      timezone: UTC+8 # tz\n")
check(odd.first?.zone == "UTC+8" && odd.first?.timeline.first?["comment"] == "a: b # c", "comments and quotes", "\(odd)")

// Pacific Time follows daylight saving: UTC-8 in winter, UTC-7 in summer
func pt(_ s: String) -> String? { When.parse(s, zone: "PT").map { fmt.string(from: $0) } }
check(pt("2027-01-22 23:59:59") == "2027-01-23 16:59" && pt("2027-07-22 23:59:59") == "2027-07-23 15:59", "PT in winter and summer")
check(pt("2027-03-13 23:59:59") == "2027-03-14 16:59" && pt("2027-03-14 23:59:59") == "2027-03-15 15:59", "PT when daylight saving starts")
check(pt("2027-11-06 23:59:59") == "2027-11-07 15:59" && pt("2027-11-07 23:59:59") == "2027-11-08 16:59", "PT when daylight saving ends")
do {
    let file = "  confs:\n    - year: 2026\n      timeline:\n        - deadline: '2026-03-09 23:59:59'\n      timezone: PT\n"      // Summer time; 364 days later it is still winter time
    let m = Schedule.build(yaml: [.sgp: file], confs: [ConfInfo.builtin[id: "sgp"]!], now: now, local: seoul).flatMap(\.milestones).first { $0.date > now }
    check(m.map { fmt.string(from: $0.date) } == "2027-03-09 16:59" && m?.zone == "PT" && m?.certainty == .estimated, "PT estimate keeps its local time", "\(m.map { fmt.string(from: $0.date) } ?? "nil")")
}

// Countdown
func left(_ d: Date, _ n: Date, _ k: Kind = .paper) -> String {
    When.timeLeft(Milestone(conf: .icml, year: 2027, round: 1, kind: k, label: "", date: d, zone: "AoE", certainty: .confirmed, note: nil), now: n, local: seoul)
}
check(left(all["icml-2027-paper"]!.date, now) == "30d 5h", "days and hours", left(all["icml-2027-paper"]!.date, now))
check(left(at("2026-12-24 20:28:30"), now) == "5h", "last day: hours")
check(left(at("2026-12-24 15:28:30"), now) == "28m", "last hour: minutes")
check(left(now.addingTimeInterval(86400), now) == "1d 0h" && left(now.addingTimeInterval(86399), now) == "23h" && left(now.addingTimeInterval(3600), now) == "1h"
      && left(now.addingTimeInterval(3599), now) == "59m" && left(now, now) == "0m", "unit boundaries")
check(left(at("2026-12-25 00:01:00"), at("2026-12-24 23:59:00")) == "2m", "midnight makes no difference")
check(left(at("2026-12-24 14:59:00"), now) == "passed", "passed deadline")
check(left(at("2026-12-25 12:00:00"), at("2026-12-24 23:59:00"), .decision) == "1d", "date only: midnight boundary")
check(left(at("2026-12-24 12:00:00"), now, .decision) == "Today", "date only: still today in the afternoon")

// Opening days
for (id, day) in [("icml-2027", "2027-08-02"), ("siggraph-2027", "2027-08-08"), ("siggraphasia-2027", "2027-11-30"), ("aaai-2027", "2027-02-16"),
                  ("iclr-2027", "2027-04-26"), ("cvpr-2027", "2027-06-22"), ("iccv-2027", "2027-10-05"), ("sgp-2027", "2027-06-21"), ("neurips-2026", "2026-12-08")] {
    expect("\(id)-opening", "\(day) 12:00")
}
check(When.opening("TBD", year: 2027, local: seoul) == nil && When.opening("December 2027", year: 2027, local: seoul) == nil, "opening day not announced")

// Damaged data must be ignored, not crash the app
for zone in ["UTC+99", "UTC-99:99", "UTC+9223372036854775807", "UTC+-5", "UTC+", "UTC+:", "GMT"] {
    check(When.offset(zone) == 0 && When.parse("2027-01-22 23:59:59", zone: zone) != nil, "impossible zone \(zone)")
}
check(When.offset("UTC+14") == 14 * 3600 && When.offset("UTC-12") == -12 * 3600 && When.offset("UTC+5:45") == 20700, "furthest zones")
do {
    var infos = ConfInfo.builtin
    for (i, p) in [0, -1, Int.max, Int.min].enumerated() { infos[i].period = p }
    check(!Schedule.build(yaml: yaml, confs: infos, now: now.addingTimeInterval(5 * 365 * 86400), local: seoul).isEmpty, "impossible period")
    let bad = #"{"overrides": {"a": 1e300, "b": -1e300, "c": 800000000}, "notifyDays": [7, -5, 9223372036854775807]}"#
    let u = try? JSONDecoder().decode(UserData.self, from: Data(bad.utf8))
    check(u.map { Set($0.overrides.keys) } == ["c"] && u?.notifyDays == [7], "impossible saved dates and days")
}

do {
    let entry = { (d: String) in "    - year: 2027\n      timeline:\n        - deadline: '\(d) 23:59:59'\n      timezone: AoE\n      date: July 5, 2027\n" }
    let twice = Schedule.build(yaml: [.icml: "  confs:\n" + entry("2027-01-22") + entry("2027-03-01")], confs: [ConfInfo.builtin[0]], now: now, local: seoul)
    check(twice.map(\.id) == ["icml-2027"] && twice[0].milestones.map(\.id) == ["icml-2027-paper", "icml-2027-paper-r2", "icml-2027-opening"], "year listed twice keeps every deadline", "\(twice.flatMap(\.milestones).map(\.id))")
}

// Reminders
let sub = eds.flatMap(\.milestones).filter { $0.date > now }
let plan = Reminders.plan(sub, days: [30, 14, 7, 3, 1, 0], now: now, describe: { fmt.string(from: $0) })
check(plan.count == min(50, Reminders.plan(sub, days: [30, 14, 7, 3, 1, 0], now: now, limit: 999, describe: { _ in "" }).count) && plan.allSatisfy { $0.fire > now } && Set(plan.map(\.id)).count == plan.count, "reminder count and duplicates")
check(Set(plan.map { "\($0.title) \($0.body) \($0.fire)" }).count == plan.count, "no two reminders look the same")
check(!plan.contains { $0.id.hasPrefix("neurips-2027") }, "no reminders for estimates")
check(plan.contains { $0.id == "icml-2027-paper@0" && fmt.string(from: $0.fire) == "2027-01-23 17:59" }, "3-hour reminder")

// ICS
let ics = ICS.export(sub, stamp: now)
check(ics.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 }, "ICS line length")
check(ics.contains("DTEND:20270123T115959Z") && ics.components(separatedBy: "BEGIN:VEVENT").count == sub.count + 1, "ICS content")
check(ICS.escape("a,b;c\nd") == "a\\,b\\;c\\nd", "ICS escaping")

// Menu bar conference
func menu(_ change: (inout UserData) -> Void) -> String? {
    var u = UserData(); change(&u)
    return Schedule.menuMilestone(eds, user: u, now: now).map { Schedule.menuTitle($0, now: now, local: seoul) }
}
check(menu { _ in } == "ICML 30d 5h", "menu: nearest deadline", "\(menu { _ in } ?? "nil")")
check(menu { $0.hidden = [.icml] } == "SIGGRAPH 35d 16h", "menu: hidden conference skipped", "\(menu { $0.hidden = [.icml] } ?? "nil")")
check(menu { $0.menuConf = .iccv } == "ICCV 78d 5h", "menu: chosen conference", "\(menu { $0.menuConf = .iccv } ?? "nil")")
check(menu { $0.menuConf = .neurips; $0.showEstimated = false; $0.hidden = [.neurips] } == "NeurIPS 133d 5h", "menu: chosen conference overrides filters", "\(menu { $0.menuConf = .neurips } ?? "nil")")
for c in ConfInfo.builtin.map(\.conf) { check(menu { $0.menuConf = c }?.hasPrefix(c.name + " ") == true, "menu: \(c.name) can be chosen") }
let icml = all["icml-2027-paper"]!
check(Schedule.menuTitle(icml, now: icml.date.addingTimeInterval(-5 * 3600 - 60), local: seoul) == "ICML 5h", "menu: last day")
check(plan.contains { $0.id == "icml-2027-paper@14" && $0.title == "ICML 2027: 14 days left" }, "reminder title")

// Dates that matter to a paper at each stage
func tracked(_ s: PaperStatus) -> [Kind] { Kind.allCases.filter(s.tracks) }
check([.idea, .experimenting, .writing].allSatisfy { tracked($0) == [.abstract, .paper] } && tracked(.rejected).isEmpty, "stages before submission, and rejected")
check([.submitted, .rebuttal].allSatisfy { tracked($0) == [.rebuttal, .decision, .opening] }
      && tracked(.accepted) == [.opening], "stages after submission")

// Helpers
var days: Set = [1, 2]; days[contains: 2] = false; days[contains: 3] = true; days[contains: 3] = true
check(days == [1, 3] && days[contains: 1] && !days[contains: 2], "set membership")
var list = [Category(id: "a", name: "A", color: 0), Category(id: "b", name: "", color: 1)]
list[id: "a"]?.color = 5; list[id: "none"]?.color = 5; list[id: "c"] = Category(id: "c", name: "C", color: 2); list[id: "b"] = nil
check(list.map(\.id) == ["a", "c"] && list[id: "a"]?.color == 5 && list[id: "b"] == nil, "lookup, change, append and remove by id")

// Storage format
var u = UserData(); u.papers = [Paper(title: "t", tasks: [PaperTask(title: "x")])]; u.hidden = [.aaai]; u.starred = [.sgp]; u.overrides = ["a": now]; u.menuConf = .cvpr
check(try! JSONDecoder().decode(UserData.self, from: JSONEncoder().encode(u)) == u, "save and restore")
check((try? JSONDecoder().decode(UserData.self, from: Data("{}".utf8))) == UserData(), "empty file loads")

// Files saved by earlier versions
let legacy = try! JSONDecoder().decode(UserData.self, from: Data(#"{"starred":["iclr","siggraphasia"],"menuConf":"siggraph","hidden":["aaai"],"papers":[{"id":"6B29FC40-CA47-1067-B31D-00DD010662DA","title":"t","conf":"cvpr","year":2027,"round":1,"status":"idea","memo":"","tasks":[]}]}"#.utf8))
check(legacy.starred == [.iclr, .siggraphasia] && legacy.menuConf == .siggraph && legacy.hidden == [.aaai] && legacy.papers[0].conf == .cvpr
      && legacy.confs == ConfInfo.builtin && legacy.categories == Category.defaults, "earlier file loads")

// Editing conferences and categories
let rows = Catalog.rows(try! Data(contentsOf: URL(fileURLWithPath: dir).deletingLastPathComponent().appendingPathComponent("catalog.json")))
let catalog = Catalog.entries(rows)
check(catalog.count > 380 && Set(catalog.map(\.id)).count == catalog.count && catalog.allSatisfy { $0.info.remoteURL != nil && !$0.info.name.isEmpty }, "catalog", "\(catalog.count)")
check(ConfInfo.builtin.allSatisfy { b in catalog.contains { $0.info.conf == b.conf && $0.info.name == b.name && $0.info.period == b.period && $0.topics.contains(b.category!) } }, "default conferences can be added back")
check(Catalog.search(catalog, "siggraph").first?.info.conf == .siggraph && Catalog.search(catalog, " acl ").first?.info.name == "ACL" && Catalog.search(catalog, "zzzz").isEmpty, "search ranking")
check(Catalog.search(catalog, "computer graphics").contains { $0.info.path?.hasPrefix("CG/") == true }, "full name search")
func names(_ c: String?) -> Set<String> { Set(Catalog.filter(catalog, category: c).map(\.info.name)) }
check(Set(Topic.all.map(\.id)).count == Topic.all.count && catalog.allSatisfy { !$0.topics.isEmpty && $0.topics.allSatisfy { Topic.find($0) != nil } }, "every conference has valid topics")
check(Topic.all.allSatisfy { !names($0.id).isEmpty } && Category.defaults.allSatisfy { c in Topic.find(c.id)?.name == c.name }, "no empty topics")
check(names("vision").isSuperset(of: ["CVPR", "ICCV", "ECCV", "3DV", "WACV"]) && names("vision").isDisjoint(with: ["ICML", "ACL", "SIGGRAPH"]), "Vision only")
check(names("graphics").isSuperset(of: ["SIGGRAPH", "SIGGRAPH Asia", "SGP", "3DV", "Eurographics", "EGSR", "SCA"]) && names("graphics").isDisjoint(with: ["ICASSP", "CVPR"]), "Graphics only")
check(names(nil).count == names("my own category").count && Catalog.filter(catalog, category: nil).count == catalog.count, "all and user-made categories show everything")
var cats = UserData(); cats.addCategory(id: "nlp", name: "NLP", colors: 8); cats.addCategory(id: "nlp", name: "NLP", colors: 8); cats.addCategory(name: "Mine", colors: 8)
check(cats.categories.map(\.name) == ["AI / ML", "Vision", "Graphics", "NLP", "Mine"] && cats.categories.map(\.color) == [0, 1, 2, 3, 4], "added categories: no duplicates, new color")
// Keeping the list up to date
let listing = #"{"truncated":false,"tree":[{"path":"AI"},{"path":"AI/acl.yml"},{"path":"SC/ih&mmsec.yml"},{"path":"types.yml"},{"path":"AI/../../x.yml"},{"path":"AI/.x.yml"},{"path":"../x.yml"},{"path":"AI/a/b.yml"},{"path":"AI/readme.md"}]}"#
check(Catalog.paths(listing: Data(listing.utf8)) == ["AI/acl.yml", "SC/ih&mmsec.yml"], "only conference files are listed")
check(["", "[]", "<html>", #"{"message":"API rate limit exceeded"}"#, #"{"truncated":true,"tree":[]}"#].allSatisfy { Catalog.paths(listing: Data($0.utf8)) == nil }, "damaged listing rejected")
let newFile = "- title: NEWCONF\n  description: 'New Conference: Graphics' # x\n  sub: CG\n  confs:\n    - year: 2024\n    - year: 2026\n      title: wrong\n"
let newRow = Catalog.row(path: "CG/new.yml", yaml: newFile)
check(newRow == Catalog.Row(name: "NEWCONF", full: "New Conference: Graphics", path: "CG/new.yml", period: 2, topics: ["graphics"]), "new conference described", "\(String(describing: newRow))")
check(Catalog.row(path: "XX/new.yml", yaml: newFile)?.topics == ["other"] && Catalog.row(path: "CG/new.yml", yaml: "<html>") == nil && Catalog.row(path: "CG/new.yml", yaml: "confs:\n  - year: 2027\n") == nil, "unknown folder, and files without a name")
check(ConfInfo.builtin.allSatisfy { b in Catalog.row(path: b.path!, yaml: yaml[b.conf]!).map { r in !r.full.isEmpty && r.period == b.period } == true }, "real files are described correctly")
let combined = Catalog.combine(rows, found: [newRow!, Catalog.Row(name: "x", full: "", path: "AI/icml.yml", period: 1, topics: [])])
check(combined.count == rows.count + 1 && Catalog.entries(combined).first { $0.info.conf == .icml }?.info.name == "ICML", "names in the app win")

let mine = Conf(rawValue: "my-1")
var custom = UserData()
custom.confs.append(ConfInfo(conf: mine, name: "KCGS", fullName: "", category: "graphics", path: nil,
                             manual: ManualDates(year: 2027, zone: "AoE", paper: "2027-03-01 23:59:59", opening: "2027-07-05 00:00:00")))
let mineEds = Schedule.build(yaml: yaml, confs: custom.confs, now: now, local: seoul)
let mineEd = mineEds.first { $0.conf == mine }!
check(mineEd.milestones.map { fmt.string(from: $0.date) } == ["2027-03-02 20:59", "2027-07-05 12:00"], "manual conference", "\(mineEd.milestones.map { fmt.string(from: $0.date) })")
check(mineEds.count == eds.count + 1, "existing conferences unchanged")
check(Schedule.build(yaml: yaml, confs: custom.confs, now: at("2028-01-01 00:00:00"), local: seoul).filter { $0.conf == mine }.count == 1, "manual conference is not estimated")
check(custom.category(of: mine)?.name == "Graphics" && custom.category(of: .icml)?.name == "AI / ML", "category lookup")
check(try! JSONDecoder().decode(UserData.self, from: JSONEncoder().encode(custom)) == custom, "edits save and restore")
custom.starred = [mine]; custom.menuConf = mine; custom.overrides = ["my-1-2027-paper": now, "my-12-2027-paper": now, "icml-2027-paper": now]
custom.papers = [Paper(title: "t", conf: mine)]
custom.remove(mine); check(custom.confs.contains { $0.conf == mine }, "conference with papers is not removed")
custom.papers = []; custom.remove(mine)
check(!custom.confs.contains { $0.conf == mine } && custom.starred.isEmpty && custom.menuConf == nil && Set(custom.overrides.keys) == ["my-12-2027-paper", "icml-2027-paper"], "conference removed")
custom.remove(category: "vision")
check(custom.categories.count == 2 && custom.category(of: .cvpr) == nil && custom.confs.contains { $0.conf == .cvpr }, "conferences stay when a category is removed")
check(When.zoneText(32400) == "UTC+9" && When.zoneText(-12600) == "UTC-3:30" && When.zoneText(0) == "UTC" && When.offset(When.zoneText(19800)) == 19800, "time zone text")

print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
