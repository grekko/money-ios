import Foundation

/// What a main-frame answer means on the Login screen (spec SB-1, SB-6, SB-9, ADR 0005). The form is a real
/// navigation there (Turbo Drive off), so the delegate sees every answer: the sign-in's redirect lands on the page
/// Money kept as the return URL, whatever it answers.
public enum LoginAnswer: Equatable, Sendable {
    /// The Login form (or a wrong password's redirect back to it): show it.
    case form
    /// Money's Login or its submit failed (a 502 behind the tunnel, a 500): "Can't reach Money" with "Try again".
    case failed
    /// Any other page of Money: the sign-in went through. Not the cookie's presence, which a session that ended on
    /// the server keeps.
    case done

    public init(url: URL, status: Int, base: URL) {
        if !LinkPolicy.sameOrigin(url, base) {
            self = .form
        } else if !LinkPolicy.isLogin(url, base: base) {
            self = .done
        } else {
            self = (200..<300).contains(status) ? .form : .failed
        }
    }
}
