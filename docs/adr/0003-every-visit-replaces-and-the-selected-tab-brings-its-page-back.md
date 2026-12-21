# Every visit replaces, and tapping the selected tab brings its page back

On 2026-12-16 the Main Operator decided "make opening a contract replace too, like Depot": Money makes every link and form a `replace` visit (Money ADR 0006), so nothing is pushed and there is no back button. A page that had one has a "‹" link in the page. This supersedes the "Where a page opens" bullet of ADR 0001 (other pages are pushed).

- **A link to a tab's page** (exact path, any query) opens in that tab, as before (SB-13). Every other page takes the place of the current tab's page.
- **Tapping the selected tab** brings its own page back when it shows another one (depot-ios ADR 0006); its own page with a sort or a month stays, and so does the Login (SB-14). Without this, a tab showing a Contract could only get its list back through the page's "‹" link.
- **Forms stay sheets** (path configuration), as before: a save (`refresh_or_redirect_to`) closes the sheet and refreshes the page behind it, Spending or a Contract.
- **A widget tap** to a page below a tab replaces that tab's page instead of pushing on it.

Rejected: pushing every page that is no tab's and keeping the web's `replace` for sorts only, which keeps the back button but leaves Money's two clients behaving differently.
