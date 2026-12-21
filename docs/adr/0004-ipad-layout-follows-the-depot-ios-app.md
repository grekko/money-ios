# The app runs natively on iPad with the Depot-App's layout

Specification decision 1 made the app iPhone-only (`TARGETED_DEVICE_FAMILY: 1`), so on the Main Operator's iPad it ran as a phone-sized window. On 2026-12-19 they asked for every Hotwire Native iOS app of theirs to use the Depot-App's iPad layout ("All ios apps in the CC using hotwire native should replicate the ipad layout configuration from the Depot iOS App"). This supersedes decision 1 and takes depot-ios ADR 0005 and the iPad parts of its ADR 0006 and 0008. Money's tabs and pages stay its own (ADR 0001).

- **Native on iPad, any window size.** The app target and the Due soon widget are `1,2`; the app allows all four orientations on iPad (`UISupportedInterfaceOrientations~ipad`) and the two landscape ones plus portrait on iPhone, as before. No `UIRequiresFullScreen` and no `sizeRestrictions`: on iPadOS 26 the iPad's own Multitasking setting decides whether the app fills the screen or opens in a window the Main Operator sizes (depot-ios ADR 0005 checked both on the simulator).
- **Tabs at the top, no sidebar.** `TabBarController` sets `mode = .tabBar`. Without it iPadOS 26 shows the tabs as a sidebar-adaptable bar. iPhone is unchanged (bottom).
- **The title moves to the leading edge on iPad.** The top tab bar takes the navigation bar's centre, so `PageViewController` sets `navigationItem.style = .editor` when the idiom is `.pad`.
- **Sheets are centred panels on iPad.** The Widget access sheet and the forms (`/new`, `/edit`, Hotwire's modal) use UIKit's `.pageSheet`/automatic style, which iPad draws as a centred panel. Nothing to set.
- **Left out of the Depot's list**: the badge dot (Money has no problem indicator), the Status tab and the Menü-Sheet (Money has no such pages, ADR 0001).

Rejected: keeping the app iPhone-only (the Main Operator's request); `UIRequiresFullScreen` (does nothing for a windowed iPad app, depot-ios ADR 0005).
