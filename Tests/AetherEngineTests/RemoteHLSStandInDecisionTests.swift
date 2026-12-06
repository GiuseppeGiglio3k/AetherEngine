import Testing

@testable import AetherEngine

/// What stands between AVPlayer and a remote HLS origin, as rules (#316, AE#495, AE#1196).
///
/// The rule that must not regress is the proxied one: AVPlayer takes no proxy configuration, so an
/// origin the host wants behind its proxy is always relayed, live or not, sidecars or not, and a
/// relay that cannot be built fails the load instead of handing AVPlayer the origin URL.
@Suite("Remote HLS stand-in decision")
struct RemoteHLSStandInDecisionTests {
    typealias Decision = RemoteHLSStandInDecision

    @Test("A proxied origin always needs the relay, whatever else is true (AE#1196)")
    func proxiedOriginAlwaysNeedsTheRelay() {
        for hasTimelineOrigin in [false, true] {
            for mayNeedRelay in [false, true] {
                #expect(Decision.relayNeed(proxied: true, hasTimelineOrigin: hasTimelineOrigin,
                                           mayNeedRelay: mayNeedRelay) == .always)
            }
        }
    }

    @Test("Without a proxy: a timeline origin always, a trust evaluator after one handshake, else never")
    func relayNeedWithoutAProxy() {
        #expect(Decision.relayNeed(proxied: false, hasTimelineOrigin: true, mayNeedRelay: false) == .always)
        #expect(Decision.relayNeed(proxied: false, hasTimelineOrigin: true, mayNeedRelay: true) == .always)
        #expect(Decision.relayNeed(proxied: false, hasTimelineOrigin: false, mayNeedRelay: true) == .ifSystemTrustRefuses)
        #expect(Decision.relayNeed(proxied: false, hasTimelineOrigin: false, mayNeedRelay: false) == .never)
    }

    @Test("A relay is mounted for live and for VOD; sidecars alone only for VOD")
    func whatIsMounted() {
        // Needs a relay: mounted, live or not, with or without sidecars. This is the proxied case.
        for isLive in [false, true] {
            for hasTracks in [false, true] {
                #expect(Decision.mounts(isLive: isLive, hasTracks: hasTracks, needsRelay: true))
            }
        }
        // No relay: only a finished program with sidecars gets a stand-in (#316).
        #expect(Decision.mounts(isLive: false, hasTracks: true, needsRelay: false))
        #expect(!Decision.mounts(isLive: false, hasTracks: false, needsRelay: false))
        #expect(!Decision.mounts(isLive: true, hasTracks: true, needsRelay: false))
        #expect(!Decision.mounts(isLive: true, hasTracks: false, needsRelay: false))
    }

    @Test("A stand-in that cannot be built fails the load for a proxied origin, never plays the origin")
    func unavailableStandIn() {
        func failure(_ proxied: Bool, _ hasTimelineOrigin: Bool) -> String? {
            Decision.failure(whenUnavailable: proxied, hasTimelineOrigin: hasTimelineOrigin).map { "\($0)" }
        }
        #expect(failure(true, false) == "\(AetherEngineError.proxiedOriginRelayUnavailable)")
        // Both set: the older refusal names it; either way the load fails.
        #expect(failure(true, true) == "\(AetherEngineError.timelineOriginRelayUnavailable)")
        #expect(failure(false, true) == "\(AetherEngineError.timelineOriginRelayUnavailable)")
        // Neither: the origin URL goes to AVPlayer and the sidecars stay on the host overlay.
        #expect(failure(false, false) == nil)
    }

    @Test("End to end over the rules: a proxied origin never reaches AVPlayer directly")
    func proxiedOriginNeverReachesAVPlayerDirectly() {
        for isLive in [false, true] {
            for hasTracks in [false, true] {
                for mayNeedRelay in [false, true] {
                    let need = Decision.relayNeed(proxied: true, hasTimelineOrigin: false, mayNeedRelay: mayNeedRelay)
                    // The load asks the origin nothing before it knows: no trust probe goes out directly.
                    #expect(need == .always)
                    #expect(Decision.mounts(isLive: isLive, hasTracks: hasTracks, needsRelay: need == .always))
                    #expect(Decision.failure(whenUnavailable: true, hasTimelineOrigin: false) != nil)
                }
            }
        }
    }
}
