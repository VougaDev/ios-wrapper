import Foundation

/// THE ACCOUNT SERVICE'S PAGES OPEN SIGNED IN. Its session in the web view lasts two weeks; the app stays signed in for
/// months. Before the web view opens one of its pages without a session there, the app hands the account service its
/// refresh token (`POST /account/app-session/`: never to the site's server, which sees access tokens) and puts the
/// answer's cookies in the web view's store. The token is not spent: it keeps working for the app.
public struct AuthWebSession {
    public static let path = "/account/app-session/"

    let auth: AppOrigin
    let clientID: String
    let userAgent: () -> String
    let transport: HttpTransport

    /// The account service's new session cookies, or nil (refused, out of reach).
    public func open(_ refreshToken: String) async -> [HTTPCookie]? {
        guard let (_, response) = try? await transport.send(Self.request(auth, clientID, refreshToken, userAgent())) else {
            return nil
        }
        return Self.read(response)
    }

    /// A form POST with the app's own client id; no cookie (the token is the whole proof).
    static func request(_ auth: AppOrigin, _ clientID: String, _ refreshToken: String, _ userAgent: String) -> URLRequest {
        var request = URLRequest(url: URL(string: auth.baseURL + path)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        var form = URLComponents()
        form.queryItems = [URLQueryItem(name: "client_id", value: clientID), URLQueryItem(name: "refresh_token", value: refreshToken)]
        // a form reads "+" as a space: URLComponents leaves it as it is
        request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        return request
    }

    /// The cookies only when the answer is a 204 carrying `sessionid`.
    static func read(_ response: HTTPURLResponse) -> [HTTPCookie]? {
        guard response.statusCode == 204 else { return nil }
        let fields = response.allHeaderFields.reduce(into: [String: String]()) { all, field in
            if let name = field.key as? String, let value = field.value as? String { all[name] = value }
        }
        let cookies = response.url.map { HTTPCookie.cookies(withResponseHeaderFields: fields, for: $0) } ?? []
        return cookies.contains(where: { $0.name == SessionCookies.session && !$0.value.isEmpty }) ? cookies : nil
    }
}
