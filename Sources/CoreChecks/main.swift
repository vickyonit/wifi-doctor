// Offline checks for WiFiDoctorCore. Run with: swift run core-checks
// The scan below is a real one from a slow home connection (names removed):
// the Mac was on 5 GHz channel 157, a louder neighbour sat on 149.
import Foundation
import WiFiDoctorCore

var failures = 0
var passed = 0
func check(_ ok: Bool, _ what: String, file: String = #fileID, line: Int = #line) {
    if ok { passed += 1 } else { failures += 1; print("FAIL \(file):\(line) \(what)") }
}

func ch(_ n: Int, _ w: Int) -> Channel {
    Channel(number: n, band: n <= 14 ? .ghz2_4 : .ghz5, widthMHz: w)
}
func nb(_ n: Int, _ w: Int, _ rssi: Int, _ name: String? = nil) -> Neighbour {
    Neighbour(networkName: name, channel: ch(n, w), rssi: rssi)
}

// MARK: Channel overlap
check(ChannelMath.overlaps(ch(157, 80), ch(149, 80)), "157 and 149 share the 149-161 block at 80 MHz")
check(!ChannelMath.overlaps(ch(52, 80), ch(36, 80)), "52 and 36 are separate 80 MHz blocks")
check(ChannelMath.overlaps(ch(36, 160), ch(52, 80)), "a 160 MHz network on 36 also covers 52-64")
check(!ChannelMath.overlaps(ch(1, 20), ch(6, 20)), "2.4 GHz channels 1 and 6 don't overlap")
check(ChannelMath.overlaps(ch(1, 20), ch(5, 20)), "2.4 GHz channels 1 and 5 overlap")
check(ChannelMath.overlaps(ch(13, 40), ch(11, 20)), "a 40 MHz network on 13 reaches 11")
check(!ChannelMath.overlaps(ch(36, 80), ch(6, 20)), "different bands never overlap")
check(ChannelMath.memberChannels(of: ch(157, 80)) == [149, 153, 157, 161], "157 at 80 MHz uses 149-161")
check(ChannelMath.memberChannels(of: ch(165, 80)) == [165], "165 has no 80 MHz block, falls back to itself")
check(ChannelMath.isRadarShared(ch(52, 80)) && !ChannelMath.isRadarShared(ch(36, 80))
      && !ChannelMath.isRadarShared(ch(149, 80)), "radar-shared range is 52-144")
check(ChannelMath.memberChannels(of: Channel(number: 37, band: .ghz6, widthMHz: 80)) == [33, 37, 41, 45],
      "6 GHz 80 MHz blocks are aligned groups of four")

// MARK: The real slow connection
let slow = Reading(networkName: nil, channel: ch(157, 80), rssi: -75, noise: -85,
                   txRateMbps: 40, phyMode: "802.11ac", security: .wpaMixed)
let scan = [
    nb(157, 80, -75),                       // our own router (names hidden)
    nb(36, 80, -73), nb(36, 160, -73), nb(36, 80, -73), nb(48, 80, -74),
    nb(149, 80, -68),
    nb(13, 40, -59), nb(6, 20, -63), nb(1, 40, -70),
]
let report = ChannelAdvisor.report(current: slow, scan: scan)
check(report.neighbours.count == scan.count - 1, "own router is dropped from the scan even without names")
check(report.ownOrSameChannel == 1, "one network set aside as possibly ours")
check(report.currentCrowding?.count == 1, "one neighbour clashes with channel 157")
check(report.currentCrowding?.loudestRSSI == -68, "the clash is the -68 dBm network on 149")
check(report.suggestion?.channel.number == 100, "suggests 100, the first fully clear block (52 is hit by the 160 MHz one)")
check(report.suggestion?.radarShared == true, "and says it is radar-shared")
check(report.suggestionWithoutRadar == nil, "no clearly better channel exists outside the radar range")
check(report.options.first { $0.channel.number == 52 }?.crowding.count == 1, "52 carries the 160 MHz neighbour")
check(!report.namesAvailable, "knows names were hidden")

let d = Diagnoser.diagnose(slow)
check(d.overall == .poor, "the slow link is rated poor")
let kinds = d.findings.map(\.kind)
check(kinds.contains(.weakSignal), "flags weak signal")
check(kinds.contains(.interference), "flags interference from the -85 dBm noise")
check(kinds.contains(.legacySecurity), "flags WPA/WPA2 mixed mode (TKIP)")
check(d.primary?.kind == .interference, "the most severe problem leads: interference (poor) before weak signal (fair)")

// MARK: After the fix: mesh unit next to the laptop
let fixed = Reading(networkName: "Home", channel: ch(36, 80), rssi: -44, noise: -92,
                    txRateMbps: 866, phyMode: "802.11ac", security: .wpa2)
let good = Diagnoser.diagnose(fixed)
check(good.overall == .good, "the fixed link is rated good")
check(good.findings.map(\.kind) == [.healthy], "and has no complaints")
check(good.primary == nil, "nothing to fix")

// Names available: every access point of our own network is left out.
let named = ChannelAdvisor.report(current: fixed, scan: [
    nb(36, 80, -44, "Home"), nb(36, 80, -60, "Home"), nb(36, 80, -72, "Neighbour"),
])
check(named.neighbours.map(\.networkName) == ["Neighbour"], "own mesh units are excluded by name")
check(named.namesAvailable, "knows names were available")
check(named.suggestion == nil, "no move suggested when our signal is 20+ dB louder than the neighbour")
let close = ChannelAdvisor.report(current: Reading(networkName: "Home", channel: ch(36, 80), rssi: -70, noise: -90,
                                                   txRateMbps: 200, phyMode: "802.11ac", security: .wpa2),
                                  scan: [nb(36, 80, -72, "Neighbour")])
check(close.suggestion?.channel.number == 149, "suggests the clear non-radar block when a neighbour is as loud as us")

// Names hidden, two mesh units and the router all on 36 at 80 MHz (the real setup
// after the fix). The app must not send people to 52, which the mesh can't use.
let meshHidden = ChannelAdvisor.report(
    current: Reading(networkName: nil, channel: ch(36, 80), rssi: -42, noise: -92,
                     txRateMbps: 866, phyMode: "802.11ac", security: .wpa2),
    scan: [nb(36, 80, -42), nb(36, 80, -37), nb(36, 80, -60), nb(149, 80, -75), nb(6, 20, -63)])
check(meshHidden.ownOrSameChannel == 3, "all three same-channel units are set aside as possibly ours")
check(meshHidden.currentCrowding == .clear, "nothing else shares channel 36")
check(meshHidden.suggestion == nil, "no channel change suggested for a healthy mesh")
check(Crowding(count: 2, loudestRSSI: -70, score: 1).label == "2 networks (loudest -70 dBm)", "crowding label")

// MARK: Capped link and 2.4 GHz
let capped = Diagnoser.diagnose(Reading(networkName: nil, channel: ch(44, 80), rssi: -58, noise: -95,
                                        txRateMbps: 54, phyMode: "802.11ac", security: .wpa2))
check(capped.findings.contains { $0.kind == .cappedRate }, "flags a 54 Mbps cap on a strong signal")
let near24 = Diagnoser.diagnose(Reading(networkName: nil, channel: ch(6, 20), rssi: -50, noise: -95,
                                        txRateMbps: 144, phyMode: "802.11n", security: .wpa2))
check(near24.findings.contains { $0.kind == .on24GHz }, "suggests 5 GHz when close on 2.4 GHz")

// MARK: Fix guides
let interference = d.findings.first { $0.kind == .interference }!
let plan = FixGuide.plan(for: interference, reading: slow, channels: report, routerAddress: "192.168.1.1")
check(plan?.destination == .routerSettings, "channel fix opens the router settings")
check(plan?.steps.first == "Open your router's settings (192.168.1.1).", "first step names the router address")
check(plan?.steps.contains { $0.contains("channel to 100") } == true, "tells you which channel to pick")
check(plan?.caution?.contains("radar") == true, "warns that 100 is radar-shared")
check(plan?.steps.contains("If 100 isn't offered, use 116 or 132. If none of these are offered, leave the channel as it is.") == true,
      "gives fallbacks for routers that don't offer 100")
let secPlan = FixGuide.plan(for: d.findings.first { $0.kind == .legacySecurity }!, reading: slow,
                            channels: report, routerAddress: nil)
check(secPlan?.steps.first == "Open your router's settings.", "works without a router address")
check(secPlan?.steps.contains { $0.contains("AES only") } == true, "security fix says AES only")
let bandPlan = FixGuide.plan(for: near24.findings.first { $0.kind == .on24GHz }!, reading: slow,
                             channels: nil, routerAddress: nil)
check(bandPlan?.destination == .macWiFiSettings, "band fix opens the Mac's Wi-Fi settings")
check(FixGuide.plan(for: good.findings[0], reading: fixed, channels: nil, routerAddress: nil) == nil,
      "healthy has no fix plan")

// MARK: Before and after (the real change: WMM on, WPA2-AES, channel 157 -> 52)
let afterSettings = Reading(networkName: nil, channel: ch(52, 80), rssi: -76, noise: -91,
                            txRateMbps: 117, phyMode: "802.11ac", security: .wpa2)
let secCheck = FixGuide.check(.legacySecurity, before: slow, after: afterSettings)
check(secCheck.resolved, "security fix is confirmed")
check(secCheck.comparisons.contains { $0.label == "Security" && $0.after == "WPA2" }, "shows the security change")
check(secCheck.comparisons.contains { $0.label == "Channel" && $0.before == "157" && $0.after == "52" },
      "shows the channel change")
let noiseCheck = FixGuide.check(.interference, before: slow, after: afterSettings)
check(noiseCheck.resolved, "interference is gone once noise drops to -91 dBm")
let weakCheck = FixGuide.check(.weakSignal, before: slow, after: afterSettings)
check(!weakCheck.resolved, "the weak signal is still there: same distance, same wall")
check(weakCheck.message.hasPrefix("Better"), "but the link improved, and it says so")
let unchanged = FixGuide.check(.weakSignal, before: slow, after: slow)
check(unchanged.message.hasPrefix("No change"), "no change is reported plainly")
let meshCheck = FixGuide.check(.weakSignal, before: slow, after: fixed)
check(meshCheck.resolved, "the mesh fixed the weak signal")

// MARK: Speed test parsing (real networkQuality -c output)
let fixture = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Tests/Fixtures/networkquality.json")
do {
    let r = try SpeedTestParser.parse(try Data(contentsOf: fixture))
    check(abs(r.downMbps - 168.46) < 0.01, "download is 168.46 Mbps, got \(r.downMbps)")
    check(abs(r.upMbps - 124.98) < 0.01, "upload is 124.98 Mbps, got \(r.upMbps)")
    check(abs(r.idleLatencyMs - 59.18) < 0.01, "idle latency is 59.18 ms")
    check(abs((r.busyLatencyDownMs ?? 0) - 571.25) < 0.1, "busy download latency is 60000/RPM")
} catch {
    check(false, "fixture parses: \(error)")
}
check((try? SpeedTestParser.parse(Data("nope".utf8))) == nil, "garbage is rejected")
check((try? SpeedTestParser.parse(Data(#"{"dl_throughput": 1}"#.utf8))) == nil, "missing fields are rejected")

// MARK: History
let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wifi-doctor-checks-\(UUID())")
let store = HistoryStore(url: dir.appendingPathComponent("history.json"), limit: 3)
check(store.load().isEmpty, "missing history reads as empty")
for i in 0..<5 {
    var r = SpeedResult(date: Date(timeIntervalSince1970: Double(i) * 60), downMbps: Double(i), upMbps: 1,
                        idleLatencyMs: 50, busyLatencyDownMs: nil, busyLatencyUpMs: nil, conditions: nil)
    r.conditions = fixed
    _ = try? store.append(r)
}
let saved = store.load()
check(saved.map(\.downMbps) == [4, 3, 2], "keeps the newest results up to the limit, newest first")
check(saved.first?.conditions?.rssi == -44, "stores the Wi-Fi conditions with each test")
try? FileManager.default.removeItem(at: dir)

print("\(passed) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
