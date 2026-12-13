.pragma library

// Curated links to public trailers published on the studios' YouTube channels.
// The list is not the subscriber catalog. Paid content and account pages stay on the provider website.
function collection(service) {
    switch (service) {
    case "Apple TV": return [
        ["4DGgue0BoD8","F1 The Movie","Apple Original Films"],
        ["xEQP4VVuyrY","Severance","Apple TV"],
        ["8ZYhuvIv1pA","Silo","Apple TV"],
        ["X4QYV5GTz7c","Foundation","Apple TV"],
        ["3u7EIiohs6U","Ted Lasso","Apple TV"]
    ]
    case "Netflix": return [
        ["T3nrpj38zSk","Drive to Survive","Formula 1  ·  Season 8"],
        ["b9EkMc79ZSU","Stranger Things","Netflix"],
        ["_InqQJRqGW4","Money Heist","Netflix"],
        ["lptctjAT-Mk","Emily in Paris","Netflix"]
    ]
    case "Disney+": return [
        ["Znsa4Deavgg","The Mandalorian","Star Wars  ·  Season 3"],
        ["LEjhY15eCx0","Inside Out 2","Pixar"],
        ["hDZ7y8RP5HE","Moana 2","Walt Disney Animation Studios"],
        ["dug56u8NN7g","Loki","Marvel Studios  ·  Season 2"],
        ["cKOegEuCcfw","Andor","Star Wars"],
        ["d9MyW72ELq0","Avatar: The Way of Water","Avatar"]
    ]
    case "Prime Video": return [
        ["0kQ8i2FpRDk","Fallout","Prime Video  ·  Teaser"],
        ["x8UAUAuKNcU","The Rings of Power","The Lord of the Rings"],
        ["GSycMV-_Csw","Reacher","Prime Video"],
        ["Y0ZsLudtfjI","Road House","Prime Video"],
        ["V8i6PB0gGOA","The Idea of You","Prime Video"]
    ]
    default: return []
    }
}

function restricted(service, url) {
    return service === "Disney+" && /^https:\/\/(?:www\.)?disneyplus\.com\/(?:[a-z-]{2,12}\/)?(?:welcome\/)?unavailable(?:[\/?#]|$)/i.test(url)
        || service === "Prime Video" && /^https:\/\/(?:www\.)?primevideo\.com\/(?:[a-z-]{2,12}\/)?servicerestricted(?:[\/?#]|$)/i.test(url)
}

// Bounded cold-start probe in Qt's isolated world. No query history, cookies, or account data.
function readiness(guestChannel) {
    return `(() => {
        if (!document.body || location.protocol !== "https:" || document.readyState === "loading") return 0
        if (["www.youtube.com","m.youtube.com","youtube.com"].includes(location.hostname)) {
            const notice = document.querySelector("ytd-consent-bump-v2-lightbox,dialog[open],[aria-modal=true],form[action*=consent]")
            if (notice && notice.getClientRects().length) return 1
            if (location.pathname === "/") {
                // YouTube hydrates its signed-out empty state *after* loadSucceeded.
                // Only replace that exact empty state, never a personalized feed or consent screen.
                if (document.querySelector("ytd-rich-item-renderer a[href*='/watch'],yt-lockup-view-model a[href*='/watch'],ytm-rich-item-renderer a[href*='/watch']")) return 1
                if (document.readyState !== "complete") return 0
                const message = document.body.innerText.slice(0,1800)
                if (/try searching to get started|thử tìm kiếm để bắt đầu/i.test(message)) return 2
                return 3
            }
            if (${guestChannel ? 'true' : 'false'} && location.pathname.indexOf('/channel/UC-9-kyTW8ZkZNDHQJ6FgpwQ') === 0) {
                // On the small 800×480 surface, show real shelves instead of the oversized hero.
                // This is a one-time viewport adjustment on the empty-feed fallback only.
                const first = document.querySelector("ytd-shelf-renderer,ytd-rich-shelf-renderer,ytd-item-section-renderer ytd-horizontal-card-list-renderer")
                if (first && first.offsetHeight > 40 && scrollY < 2) {
                    const y = first.getBoundingClientRect().top
                    if (y > innerHeight * .55) scrollTo({top:Math.max(0, y-108),behavior:"instant"})
                    return 1
                }
                if (document.readyState !== "complete") return 0
                return 3
            }
            if (document.querySelector("video,ytd-rich-item-renderer,ytd-video-renderer,ytd-thumbnail,yt-lockup-view-model,ytd-channel-name,ytm-compact-video-renderer")) return 1
            if (document.readyState !== "complete") return 0
        }
        return document.body.getClientRects().length && document.body.scrollHeight > 24 &&
            (document.querySelector("button,a[href],video,input,main,h1") || document.readyState === "complete") ? 1 : 0
    })()`
}

// A call takes audio focus. Remember the stop until a fresh user gesture, even for players
// which insert another media element after a pause. This only runs in the isolated JS world.
function holdMedia() {
    return `(() => {
        function stop(media) { if (media instanceof HTMLMediaElement) media.pause() }
        document.querySelectorAll("video,audio").forEach(stop)
        if (window.__ce437Held) return
        function onPlay(e) { stop(e.target) }
        function release(e) {
            if (!e.isTrusted) return
            window.__ce437Held = false
            document.removeEventListener("play", onPlay, true)
            document.removeEventListener("pointerdown", release, true)
            document.removeEventListener("keydown", release, true)
        }
        window.__ce437Held = true
        document.addEventListener("play", onPlay, true)
        document.addEventListener("pointerdown", release, true)
        document.addEventListener("keydown", release, true)
    })()`
}
