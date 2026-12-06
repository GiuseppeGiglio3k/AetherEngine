import Foundation

/// What stands between AVPlayer and a remote HLS origin, decided apart from the load that acts on it.
///
/// Three things can put the engine's loopback server in front of a remote master: text sidecars
/// to inject (#316), a certificate the system refuses and the host accepts (AE#495), and an origin
/// the host wants behind its proxy (AE#1196). The last one is the one that must not go wrong:
/// AVPlayer takes no proxy configuration, so an origin URL in its hands is a request past the
/// proxy. These are pure functions so that rule has tests of its own.
enum RemoteHLSStandInDecision {

    /// Whether a relay is wanted, as far as that is known before the origin is asked anything.
    enum RelayNeed: Equatable {
        /// A timeline origin lives in the playlists the relay serves, and a proxied origin may
        /// only be fetched by the engine.
        case always
        /// A host has answered the trust evaluator: one handshake with the origin decides.
        case ifSystemTrustRefuses
        case never
    }

    static func relayNeed(proxied: Bool, hasTimelineOrigin: Bool, mayNeedRelay: Bool) -> RelayNeed {
        if hasTimelineOrigin || proxied { return .always }
        return mayNeedRelay ? .ifSystemTrustRefuses : .never
    }

    /// Whether anything is stood in front of the origin. False: AVPlayer opens the origin URL.
    ///
    /// A live source has no finished program to describe in a sidecar rendition, so only a relay
    /// stands in for it.
    static func mounts(isLive: Bool, hasTracks: Bool, needsRelay: Bool) -> Bool {
        isLive ? needsRelay : (hasTracks || needsRelay)
    }

    /// What it means that the stand-in could not be built. Nil: AVPlayer gets the origin URL and
    /// the declared sidecars stay on the host overlay, the behaviour before #316.
    ///
    /// Never nil for a proxied origin: the load fails rather than fetch it without the proxy.
    static func failure(whenUnavailable proxied: Bool, hasTimelineOrigin: Bool) -> AetherEngineError? {
        // Played from the origin, the stream would run on its own clock while the host reads
        // item time: no picture of the item is better than one off by the origin.
        if hasTimelineOrigin { return .timelineOriginRelayUnavailable }
        if proxied { return .proxiedOriginRelayUnavailable }
        return nil
    }
}
