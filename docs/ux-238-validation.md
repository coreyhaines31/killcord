# UX improvements, December 10, 2026

Issue: [#238](https://github.com/coreyhaines31/killcord/issues/238).

The panel prioritizes amounts and current exceptions. It shows unavailable and partial totals explicitly, keeps one freshness line per account, and moves longer explanations into details. Account actions select the relevant account in Settings. Providers separates connected accounts from a searchable catalog. Spending caps defaults to services the person uses and distinguishes provider verification from personal confirmation. Alerts save on Return or focus loss, retain the previous value after invalid input, and disclose optional account overrides.

All screenshots use sample data. Settings previews now use the actual window widths (700 points for sidebar panes, 560 for other panes).

| Screen | Before | After |
| --- | --- | --- |
| Panel | ![Previous panel](screenshots/ux-238-panel-before.png) | ![Quieter panel](screenshots/ux-238-panel-after.png) |
| Alerts | ![Previous alerts](screenshots/ux-238-alerts-before.png) | ![Simplified alerts](screenshots/ux-238-alerts-after.png) |

![Dark panel](screenshots/ux-238-panel-dark.png)

![Searchable provider picker](screenshots/ux-238-provider-picker.png)

## Local validation

- Full core suite: 532 tests in 119 suites, exit 0.
- Full Xcode suite: 30 tests, zero failures, exit 0.
- Account interaction and render tests rerun after first-run and empty-list refinements: four tests, zero failures, exit 0. This also rebuilt the final app sources.
- Strict SwiftLint and `git diff --check`: exit 0.
- Inspected real AppKit renders in light and dark, unavailable totals, context-selected accounts, provider discovery, and the panel at 360 points of available height.
- Regression coverage includes missing readings versus reported zero, separate day/month coverage, balance-only accounts, non-USD menu bar totals, and alert drafts that do not change saved thresholds before a valid commit.

The render checks use in-memory accounts and fake data. No live provider connections, real key replacement, notification delivery, or Intel runtime validation was performed for this UX pass. Xcode continues to emit the existing AppIntents/linkd diagnostics while the test command exits 0.
