import Foundation
import Testing
@testable import CacheboxCore

// Everything below is made up and runs against a test server on 127.0.0.1; nothing here talks to
// geocaching.com.
//
// Why these tests exist: on a real device "Logs aktualisieren" ended in "Keine Verbindung zu
// geocaching.com (Zu viele HTTP-Umleitungen)". A cache page always answers 301 and points at the
// address with the cache name in it, and URLSession, which followed that redirect on its own, put the
// cookies of its own storage in place of the `Cookie` header - so the second request arrived without
// the session, and geocaching.com sent it to the sign-in page and back again.

private let pageWithToken = """
<html><body><script>var userToken = 'TKN-REDIRECT';</script></body></html>
"""

/// A page that says "please sign in", as geocaching.com serves it with status 200.
private let signInPage = """
<html><body><form name="signInForm" id="signin-form"></form></body></html>
"""

@Suite struct GCWebRedirectTests {
    // MARK: - Building the next request

    @Test func followsARelativeLocation() throws {
        var request = URLRequest(url: URL(string: "https://www.geocaching.com/geocache/GC1?decrypt=y")!)
        request.setValue("gspkauth=secret", forHTTPHeaderField: "Cookie")
        let next = try #require(GCWebURLSessionClient.redirect(of: request, response: answer(301, "/geocache/GC1_der-name")))
        #expect(next.url?.absoluteString == "https://www.geocaching.com/geocache/GC1_der-name")
        #expect(next.value(forHTTPHeaderField: "Cookie") == "gspkauth=secret")
    }

    @Test func keepsTheCookieInsideGeocachingCom() throws {
        var request = URLRequest(url: URL(string: "https://www.geocaching.com/img/1.jpg")!)
        request.setValue("gspkauth=secret", forHTTPHeaderField: "Cookie")
        let next = try #require(GCWebURLSessionClient.redirect(
            of: request, response: answer(302, "https://imgcdn.geocaching.com/img/1.jpg")))
        #expect(next.value(forHTTPHeaderField: "Cookie") == "gspkauth=secret")
    }

    @Test func dropsTheCookieAtAForeignHost() throws {
        var request = URLRequest(url: URL(string: "https://www.geocaching.com/pocket/downloadpq.ashx?g=1")!)
        request.setValue("gspkauth=secret", forHTTPHeaderField: "Cookie")
        let next = try #require(GCWebURLSessionClient.redirect(
            of: request, response: answer(302, "https://files.example.com/pq.zip")))
        #expect(next.url?.host() == "files.example.com")
        #expect(next.value(forHTTPHeaderField: "Cookie") == nil)
    }

    @Test func takesOverACookieTheRedirectSets() throws {
        var request = URLRequest(url: URL(string: "https://www.geocaching.com/geocache/GC1")!)
        request.setValue("gspkauth=secret", forHTTPHeaderField: "Cookie")
        let next = try #require(GCWebURLSessionClient.redirect(
            of: request, response: answer(302, "/geocache/GC1", cookies: "pref=1; Path=/")))
        let header = next.value(forHTTPHeaderField: "Cookie")
        #expect(header?.contains("gspkauth=secret") == true)
        #expect(header?.contains("pref=1") == true)
    }

    @Test func aNewValueReplacesTheOldOneInsteadOfStandingNextToIt() throws {
        var request = URLRequest(url: URL(string: "https://www.geocaching.com/geocache/GC1")!)
        request.setValue("gspkauth=alt; CGID=abc", forHTTPHeaderField: "Cookie")
        let next = try #require(GCWebURLSessionClient.redirect(
            of: request, response: answer(302, "/geocache/GC1", cookies: "gspkauth=neu; Path=/")))
        #expect(next.value(forHTTPHeaderField: "Cookie") == "gspkauth=neu; CGID=abc")
    }

    @Test func aCookieTheAnswerLetsExpireGoesAway() throws {
        var request = URLRequest(url: URL(string: "https://www.geocaching.com/geocache/GC1")!)
        request.setValue("gspkauth=secret; pref=1", forHTTPHeaderField: "Cookie")
        let next = try #require(GCWebURLSessionClient.redirect(
            of: request,
            response: answer(302, "/geocache/GC1",
                             cookies: "pref=; Path=/; Expires=Thu, 01 Jan 1970 00:00:00 GMT")))
        #expect(next.value(forHTTPHeaderField: "Cookie") == "gspkauth=secret")
    }

    @Test func aForeignHostGetsNothingAtAll() throws {
        var request = URLRequest(url: URL(string: "https://www.geocaching.com/pocket/downloadpq.ashx?g=1")!)
        request.setValue("gspkauth=secret", forHTTPHeaderField: "Cookie")
        let next = try #require(GCWebURLSessionClient.redirect(
            of: request, response: answer(302, "https://files.example.com/pq.zip", cookies: "pref=1")))
        #expect(next.value(forHTTPHeaderField: "Cookie") == nil)
    }

    @Test func answersThatAreNoRedirect() {
        let request = URLRequest(url: URL(string: "https://www.geocaching.com/geocache/GC1")!)
        #expect(GCWebURLSessionClient.redirect(of: request, response: answer(200, nil)) == nil)
        #expect(GCWebURLSessionClient.redirect(of: request, response: answer(302, nil)) == nil)
        #expect(GCWebURLSessionClient.redirect(of: request, response: answer(304, "/other")) == nil)
    }

    @Test func recognisesTheSignInAddress() {
        #expect(GCWebParser.isSignInURL(URL(string: "https://www.geocaching.com/account/signin?returnUrl=%2f")!))
        #expect(GCWebParser.isSignInURL(URL(string: "https://www.geocaching.com/account/login")!))
        #expect(!GCWebParser.isSignInURL(URL(string: "https://www.geocaching.com/geocache/GC1")!))
    }

    // MARK: - Over real HTTP against a test server

    /// The cache page points at the address with the name in it - the session has to survive that step.
    @Test func carriesTheSessionThroughARedirect() async throws {
        let server = try TinyHTTPServer { request in
            let signedIn = (request.headers["cookie"] ?? "").contains("gspkauth=secret")
            switch request.path {
            case "/geocache/GCTEST1":
                return .init(status: 301, headers: ["Location": "/geocache/GCTEST1_der-name"])
            case "/geocache/GCTEST1_der-name":
                // without the session geocaching.com sends the visitor to the sign-in page, which sends
                // them back here - that is the circle the device ran into
                guard signedIn else {
                    return .init(status: 302, headers: ["Location": "/account/signin?returnUrl=%2fgeocache%2fGCTEST1"])
                }
                return .init(json: pageWithToken, contentType: "text/html")
            case "/account/signin":
                return .init(status: 302, headers: ["Location": "/geocache/GCTEST1_der-name"])
            default:
                return .init(status: 404, json: "nope", contentType: "text/html")
            }
        }
        try await server.start()
        defer { server.stop() }

        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret")),
                                   addresses: .init(web: server.baseURL, imageCDN: server.baseURL))
        let page = try await session.text(for: GCWebParser.cachePageURL(code: "GCTEST1", web: server.baseURL))
        #expect(GCWebParser.userToken(in: page) == "TKN-REDIRECT")
    }

    /// The circle the real session ran into on the device: the page renders, sets something and points at
    /// its own address, expecting to see it on the next call. Without carrying the cookie over, the
    /// condition is never met and the walk goes round until it gives up.
    @Test func aPageThatSetsACookieAndPointsAtItselfGoesThrough() async throws {
        let server = try TinyHTTPServer { request in
            guard request.path == "/geocache/GCTEST1" else {
                return .init(status: 404, json: "nope", contentType: "text/html")
            }
            guard (request.headers["cookie"] ?? "").contains("pref=1") else {
                return .init(status: 302, headers: ["Location": "/geocache/GCTEST1",
                                                    "Set-Cookie": "pref=1; Path=/"])
            }
            return .init(json: pageWithToken, contentType: "text/html")
        }
        try await server.start()
        defer { server.stop() }

        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret")),
                                   addresses: .init(web: server.baseURL, imageCDN: server.baseURL))
        let page = try await session.text(for: GCWebParser.cachePageURL(code: "GCTEST1", web: server.baseURL))
        #expect(GCWebParser.userToken(in: page) == "TKN-REDIRECT")
    }

    /// `decrypt=y` is what set that circle off, and the page is not read for the hint anyway.
    @Test func theCachePageIsAskedForWithoutDecrypt() {
        let url = GCWebParser.cachePageURL(code: "GCTEST1", web: URL(string: "https://www.geocaching.com")!)
        #expect(url.absoluteString == "https://www.geocaching.com/geocache/GCTEST1")
    }

    /// Being sent to the sign-in page is an answer, not a step: say the session is gone and stop.
    @Test func aRedirectToTheSignInPageEndsAsAnExpiredSession() async throws {
        let server = try TinyHTTPServer { request in
            switch request.path {
            case "/account/signin":
                return .init(json: signInPage, contentType: "text/html")
            default:
                return .init(status: 302, headers: ["Location": "/account/signin?returnUrl=%2fx"])
            }
        }
        try await server.start()
        defer { server.stop() }

        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "alt")),
                                   addresses: .init(web: server.baseURL, imageCDN: server.baseURL))
        let error = await #expect(throws: GCWebError.self) {
            try await session.text(for: server.baseURL.appending(path: "/geocache/GCTEST1"))
        }
        #expect(error?.isSessionExpired == true)
        // the message names the way it took, so that a report from a device says where it bounced
        #expect(error?.localizedDescription.contains("/account/signin") == true)
    }

    /// The sign-in page with status 200 in place of the page that was asked for means the same.
    @Test func theSignInPageInsteadOfThePageEndsAsAnExpiredSession() async throws {
        let server = try TinyHTTPServer { _ in .init(json: signInPage, contentType: "text/html") }
        try await server.start()
        defer { server.stop() }

        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "alt")),
                                   addresses: .init(web: server.baseURL, imageCDN: server.baseURL))
        let error = await #expect(throws: GCWebError.self) {
            try await session.text(for: server.baseURL.appending(path: "/geocache/GCTEST1"))
        }
        #expect(error?.isSessionExpired == true)
        #expect(error?.localizedDescription.contains("/geocache/GCTEST1") == true)
    }

    /// A server that points in a circle without ever reaching the sign-in page: stop after a few steps
    /// and say where it went round, instead of URLSession's "too many HTTP redirects".
    @Test func stopsWhenTheServerPointsInACircle() async throws {
        let server = try TinyHTTPServer { request in
            .init(status: 302, headers: ["Location": request.path == "/a" ? "/b" : "/a"])
        }
        try await server.start()
        defer { server.stop() }

        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret")),
                                   addresses: .init(web: server.baseURL, imageCDN: server.baseURL))
        do {
            _ = try await session.text(for: server.baseURL.appending(path: "/a"))
            Issue.record("the circle should have stopped the request")
        } catch let error as GCWebError {
            guard case .redirectLoop(let addresses) = error else {
                Issue.record("wrong error: \(error)")
                return
            }
            #expect(addresses.count == GCWebURLSessionClient.maxRedirects + 2)
            #expect(error.errorDescription?.contains("/a → /b") == true)
        }
    }

    // MARK: - The whole jar, not only gspkauth

    @Test func theHeaderCarriesEveryCookieOfTheSession() {
        let cookie = GCWebCookie(value: "secret", others: ["CGID": "abc", "ASP.NET_SessionId": "xyz"])
        #expect(cookie.header == "gspkauth=secret; ASP.NET_SessionId=xyz; CGID=abc")
    }

    @Test func theSessionCookieIsNotRepeatedAmongTheOthers() {
        let cookie = GCWebCookie(value: "secret", others: ["gspkauth": "alt", "leer": ""])
        #expect(cookie.header == "gspkauth=secret")
    }

    @Test func aCookieStoredByTheOlderVersionStillReads() throws {
        let old = #"{"name":"gspkauth","value":"secret","savedAt":759000000}"#
        let cookie = try JSONDecoder().decode(GCWebCookie.self, from: Data(old.utf8))
        #expect(cookie.value == "secret")
        #expect(cookie.others.isEmpty)
        #expect(cookie.header == "gspkauth=secret")
    }

    @Test func cookiesOfTheSiteAndOfOthers() {
        #expect(GCWebCookie.belongs(domain: ".geocaching.com", to: "www.geocaching.com"))
        #expect(GCWebCookie.belongs(domain: "www.geocaching.com", to: "www.geocaching.com"))
        #expect(GCWebCookie.belongs(domain: "127.0.0.1", to: "127.0.0.1"))
        #expect(!GCWebCookie.belongs(domain: "example.com", to: "www.geocaching.com"))
        #expect(!GCWebCookie.belongs(domain: "", to: "www.geocaching.com"))
    }

    // MARK: - Helper

    private func answer(_ status: Int, _ location: String?, cookies: String? = nil) -> HTTPURLResponse {
        var fields: [String: String] = [:]
        if let location { fields["Location"] = location }
        if let cookies { fields["Set-Cookie"] = cookies }
        return HTTPURLResponse(url: URL(string: "https://www.geocaching.com/")!, statusCode: status,
                               httpVersion: "HTTP/1.1", headerFields: fields)!
    }
}
