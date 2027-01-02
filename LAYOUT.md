# Layout & Screens

Structural reference for every screen: layout and UI elements only — **no visual style** (no colors, fonts, spacing).

> Keep this file current: whenever a screen's layout or element structure changes, update the matching section here. See CLAUDE.md.

## Navigation shell

`AppShell` — `NavigationBar` (bottom) with 5 tabs: **Dashboard · Transactions · Budgets · Analytics · Settings**. The Dashboard tab is labelled "Month". The Settings tab holds the data catalog (categories, tags, …). Horizontal drag on the nav bar switches tabs. Tab change is instant (the shell's IndexedStack); no body transition — animating the shell itself duplicates its GlobalKey. Root route intercepts system back: requires a second back press within 2s to exit (toast on first press).

The header's investments button (`AppTopBar`, left of the gear) opens **Investments**, also pushed over the shell.

The header gear (`AppTopBar`) opens a separate **Account** hub (Profile · Export · Backup) pushed over the shell — distinct from the Settings tab.

---

## Shared widgets (referenced by role)

| Widget | Layout it provides |
| --- | --- |
| `CatalogScaffold` | Shell of the Settings catalogs: header with back button or selection actions, optional fixed header, list or its loading/empty state, "+ Add" FAB. |
| `FormSheet` | Bottom-sheet form: title, name field, other fields, full-width "Save". |
| `EntryScaffold` | Frame of the entry screens: Material AppBar (down-chevron, optional title and actions), scrolling fields, a line naming what stops the save, "Save" always in the same place ("Next" beside it on the steps that can be passed over), `BottomActionPanel` below. Keeps the row of the open panel in view. |
| `FieldRow` | Field name left, value (or placeholder) right, chevron or clear button. Read-only: no chevron. |
| `TextFieldRow` | A `FieldRow` whose value is typed in place, in one line or growing up to a few. |
| `MoreFieldsRow` | One row standing for several optional fields; a tap swaps it for them. |
| `FieldRows` | Column of rows with a divider between them. |
| `NotesField` | Multiline notes closing an entry form. |
| `LabelledAmount` | Name of the amount above its `AmountInputField` (budget limit, goal target, wish price). |
| `showChoiceSheet` | Bottom sheet as tall as its options; the current one is checked, a tap picks and closes. |
| `TypeTabs` | Transaction types as a row of text tabs; wraps when they don't fit. |
| `AppTopBar` | Shared in-body top header (no Material AppBar). Left: month name (with the year only when it isn't the current one), its two chevrons (month ±1) at the right end, **or** a display title. When given the page's `PageController`, the month label tracks the swipe continuously (sliding filmstrip revealing the incoming month) instead of flipping on settle. Trailing: optional actions (`TopBarCircleButton`s) then the investments button and a settings gear that pushes the Account hub. In selection mode swaps to: leading X (clear) · "N selected" · trailing trash (delete). Investments button and gear hideable, together. |
| `TopBarCircleButton` | Circular header action; used for chevrons, gear, and per-screen actions (filter, active/expired eye). |
| `BottomActionPanel` | In-screen animated bottom panel (not modal). Height 0→content, rounded top. Hosts pickers. Swaps its content in place while open. |
| `AmountInputField` | Amount hero as an editable text field using the device's numeric keyboard, with the currency symbol after it. Keyboard action key = "Next". Used as the amount hero on the expense/budget/goal/recurring entry screens. |
| `ExpenseFilterSheet` | Modal sheet. "Filters" title; scrolling body: Type (chips: expense, income, refund, savings), Date (From · To, each clearable once set) and Amount (Minimum · Maximum), always shown; then collapsible multi-select rows, one open at a time (name left, summary of the selection or "Any" right): Category, Tags, Payment method, Event and Project (chips; Event/Project only when any exist). Pinned "Clear"/"Apply" Row. Within a section any selected value matches; sections combine. The Category section is a checkbox tree grouped by transaction type: a type header, then each root category followed by its subcategories, indented by depth; checking a parent filters its whole subtree. An inverted From/To or Min/Max range is swapped on Apply with a warning toast. |
| `CategoryPickerContent` | Drill-down picker, embedded. Header naming the level once ("Category" at the root; inside a branch, back arrow + ancestors › branch, the whole header goes back) + ListView of rows (name, check on the current selection and on the branches leading to it, chevron on branches). Leaf selects; branch descends. Message when there is nothing to pick. With `allowBranches` (budget entry only), each entered branch lists an "All of X" row first, which selects the branch itself. |
| `SimplePickerContent` | Single-select, embedded. Title + ListView of ListTiles; tap selects. Optional: check on the current selection, leading clear row, message when there is nothing to pick. |
| `TagPickerContent` | Grouped multi-select, embedded. Group label + Wrap of FilterChips per group. Confirmed via external "Next". |
| `CategoryMark` | A category's mark: its picked icon, or its initial. |
| `EntityListTile` | Catalog row: `EntityAvatar` (emoji or initial; `CategoryMark` on Categories), name, optional line below, star or chevron; checkbox, edit pencil and drag handle while selecting. |
| `HubTile` | Tappable box of the Manage grid: icon above the title. Wide variant, for a whole row: icon beside the title and an optional line below it. |
| `HairlineListTile` | Account hub row: leading icon, title, optional text below, trailing chevron (or a custom widget). |
| `showEntityFormSheet` | `FormSheet` with Name, optional Icon (with a live avatar preview), optional "Favorite" switch and optional color swatches. For a category, the icon is a grid of predefined ones below the colors, only while category icons are on. |
| `showEventProjectFormSheet` | `FormSheet` with Name, multiline Description, and Start and End date `FieldRow`s. |
| `MonthPickerContent` | Month picker, embedded. Year stepper Row + 3-col grid of 12 months. |
| `AppCard` | Rounded surface container, configurable padding/margin. |
| `SearchField` | Search text field: leading search icon, hint, trailing clear button when non-empty. Used by Transactions and Budgets. |
| `TargetRow` | Amount moving toward a target. Line 1: name + leading figure; line 2: detail + what the figure is; then `ThinProgressBar`, an optional note and an optional line with what the previewed wishes would leave. A pencil at the end, beside the name, opens the editor; the rest of the row opens what is behind the figure. In selection mode, a leading Checkbox and no pencil. Used for budgets and goals. |
| `ThinProgressBar` | Thin horizontal progress bar (track + fill, and optionally what the previewed wishes would add after it, up to the end of the track). Budget progress. |
| `WishRow` | A wish: photo (or a gift in its place), title (up to 2 lines), category and tags, price or "No price", and the switch that previews it (disabled without a price; none on bought wishes). Leading Checkbox instead of the switch in selection mode. |
| `WishPreviewLine` | "X with N wishes": what a figure would become with the previewed wishes. |
| `WithWishPreviewButton` | Floating ✕ over a screen's body, at the bottom corner across from its own FAB, only while some wish is previewed. Tap stops previewing them all, with a toast that can undo it. On Dashboard, Budgets and Analytics. |
| `ErrorRetry` | Centered async-failure placeholder: alert icon, message, outlined "Retry" button. Shown in place of a stuck spinner when a section/month load fails (Analytics sections, Dashboard month). |
| `EmptyState` | Centered "nothing here" placeholder. On whole screens: a figure (`CanutArt`: nothing yet, or nothing found), the text, an optional line on what to do and an optional action; scrolls when short of room. In the pickers opened from an entry screen: the text alone. |
| `CanutArt` | Decorative figure of an empty state, skipped by screen readers. |

---

## Screens

### Dashboard (`dashboard_screen.dart`)
- **Header**: `AppTopBar` in month mode, shared across months (month name · chevrons · settings gear). Selection mode (long-press a transaction): "N selected", X (clear), trash (delete-confirm). It forms one continuous band with the hero below.
- **FAB**: "＋ Add" (icon and label) → ExpenseEntryScreen (new). Tap, or drag up to interactively pull the entry screen up from the bottom (finger is the animation motor).
- **Body**: horizontal `PageView` of month pages (swipe = month ±1, kept in sync with the header). Each page is its own scroll view, with pull-to-refresh, top→bottom:
  1. **Hero** (pinned): large balance amount (income − spent − savings), a line saying what it is left from ("left of X earned", "over the X earned", or "no income this month"), the **month strip** (one bar split in spent · savings · left; when overspent, the excess takes the last stretch), and the Spent and Savings amounts keyed to it. Spent excludes savings. With previewed wishes, only in the current month: a `WishPreviewLine` under what it is left from, and their own stretch of the strip, taken from what is left. **Collapses on scroll** to the balance amount alone. While a month loads or fails, the hero stays, empty.
  2. **Recurring-due row** (only when recurring occurrences are pending and not in selection mode): "N recurring to review" + chevron → `/settings/recurring`, where they are confirmed or skipped.
  3. **Active budgets** (if any; up to 4, two columns, one budget takes the full width): name + percent spent, then `ThinProgressBar` (with the previewed wishes that count in it, in the current month). No visible header. Tapping one switches to the Budgets tab.
  4. Transactions **grouped by day**: per-day header (weekday and day, after "Today" or "Yesterday" when it applies, and what was spent that day at the end; no figure when nothing counts as spending or the day is still to come) followed by the day's card of transaction rows, split by hairlines (selection Checkbox when selecting; `CategoryMark`, unless category icons are off on Account › Profile; title, a line with the category and "Scheduled" for future-dated rows, amount, with a sign only on money coming in). Future-dated rows are listed but left out of the hero totals until their day. `EmptyState` "No transactions" when empty. Tap = edit / toggle; long-press = select.
- On load failure the page shows `ErrorRetry` under the hero instead of the list.

### Transactions (`expenses_screen.dart`)
- **Header**: `AppTopBar` title "Transactions", trailing filter action (tinted when any filter other than the "This month" range is active) → `ExpenseFilterSheet` + settings gear. Selection mode: "N selected", X, trash.
- **Search field** (fixed, full width, hidden in selection mode): leading search icon, hint with the query syntax, trailing clear button when non-empty.
- **Filter chips** (fixed, below the search, one horizontally scrolling row, hidden in selection mode): "This month" toggle, then one removable chip per filter in use (date range, type, amount, category, tags, payment method, event, project; "Name +N" with several values). The chip opens the filter sheet; its ✕ drops only that filter. The screen opens with the chip on (date range = current month); tapping it clears the date range, tapping again restores the current month. Picking another range in the filter sheet turns it off. Query syntax (`TransactionQuery`, `domain/search/transaction_search.dart`): space-separated terms, all must match; plain text matches the shown title (description, or category without one) or notes (case/accent-insensitive); `>`, `<`, `>=`, `<=`, `=`, `!=` + number compare the amount; a bare number matches the exact amount or the text. The search applies on top of the filters.
- **FAB**: "＋ Add" (icon and label) → ExpenseEntryScreen (new). Tap, or drag up to interactively pull the entry screen up from the bottom (finger is the animation motor).
- **Body**: live, lazily built list: results header (large signed net over "N results") then transactions **grouped by day** like the Dashboard (same day headers — with the month for days of another month, and the year for those of another year — and cards of shared `ExpenseRow`s). `EmptyState`: "No matching transactions" + "Clear filters" (drops the search and every filter, "This month" included) when searching/filtering, otherwise "No transactions". Loading centered; `ErrorRetry` on failure. Tap = edit/toggle; long-press = select.

### Budgets, Goals & Wishes (`budgets_screen.dart`)
Three collections behind a `SegmentedButton` toggle (Budgets | Goals | Wishes).
- **Header**: `AppTopBar` title "Budgets" + archive toggle + settings gear. The toggle's meaning follows the tab: active↔expired budgets, in-progress↔completed goals, or pending↔bought wishes. Selection mode: "N selected", X, trash (deletes from whichever tab is active).
- **Tab toggle** (hidden in selection mode): full-width `SegmentedButton` — Budgets / Goals / Wishes. Kept in sync with the body `PageView` (tapping animates the page; swiping updates the segment). Switching clears selection.
- **FAB**: "＋ Add" (icon and label) → BudgetEntryScreen (Budgets tab), GoalEntryScreen (Goals tab) or WishEntryScreen (Wishes tab), new. Tap, or drag up to interactively pull the entry screen up from the bottom.
- **Body**: horizontal `PageView` (swipe budgets ↔ goals ↔ wishes, mirroring the Dashboard month swipe; disabled in selection mode). Each page is its own scroll view, live (no refresh), top→bottom:
  1. **Summary**, continuing the header: "N of M within the limit", "N goals in progress", or the count of "Expired"/"Completed" ones; for wishes, the sum of their prices over "N wishes, M previewed" or "N bought". Text only. Scrolls away under the tabs. Absent when the tab has nothing.
  2. **Search field** (hidden in selection mode and when the tab has nothing): filters the list by name; the text is shared by the tabs.
  3. The rows: `TargetRow`s, text and bar only, for budgets and goals; `WishRow`s for wishes, newest first:
  - **Budgets**: figure = what is left ("left"), what was exceeded ("over") or, once expired, what was not used ("unspent"); detail = "spent of limit"; note = projected spend at the end of the month or period, only as a warning: an active budget still within its limit that will pass it at this pace; while a previewed wish counts in an active budget (by its category, one above it, or a tag), its share of the bar and a line saying what would be left, or by how much it would be exceeded.
  - **Goals**: figure = what is missing ("to go") or, once reached, the amount saved ("reached"); detail = "saved of target"; note = "save X/month" when a deadline is set.
  - Tapping a budget or a goal opens the transactions it tracks (budget and goal details, under Analytics), over this tab: back returns to the list. Its pencil opens the editor. Tapping a wish edits it.
  - All: `EmptyState`, a different one when the search matches nothing; `ErrorRetry` when loading fails; long-press = select, and then tap = toggle.

### Analytics (`analytics_screen.dart` + `analytics/analytics_sections.dart`)
Sectioned screen navigated by a section FAB.
- **Header**: `AppTopBar` + settings gear — month pager on month-scoped sections; Events, which isn't tied to a month, shows its title instead.
- **Section FAB**: FAB showing the current section's own icon (no label), at the bottom right or left. Tap opens a bottom-sheet menu listing every section, each with its icon (current highlighted with a check). Drag gestures: a **vertical** drag steps sections one at a time (up = next, down = previous); a **short horizontal** drag towards the other side toggles between the two **preferred** sections (Categories ↔ Tags); a horizontal drag **past the middle of the screen** moves the button to that side, where it stays between launches (`sectionFabOnLeftProvider`). None collides with the body's horizontal month swipe (that lives in the PageView). The wishes' ✕ (`WithWishPreviewButton`) is always on the other side, and swaps with it. While a switch is armed, a **centred floating preview card** (`_SectionPreviewCard`: target section's icon + name) appears mid-screen over the body. Section order: Categories · Tags · Events.
- **Body**: a `PageView` — month-scoped sections are swipeable left/right to change month (tracked by the header label + chevrons, mirroring Dashboard); Events disables the swipe. Each page is its own scroll view with pull-to-refresh.
- **Month header** (`SpendingHeader`, pinned, one with the top bar; Categories and Tags): spent in the month (refunds taken off), "Spent", how it compares with the month before (a month in progress, with the same days of it; nothing without earlier data), and `MonthBars`: the six months of its block, the selected one highlighted; tapping another goes to it. **Collapses on scroll** to the figure alone. With previewed wishes, only in the current month: a `WishPreviewLine` under "Spent", and their part on top of its bar. Without any spending in the six months, no bars. While it loads or fails, the header stays, empty. Events only has the rounded end of the header (`SkyEdge`).
- **Sections**:
  - **Categories** (preferred): "Against your average", up to three lines with the categories that moved the most (name, difference; not tappable; nothing when none stands out or there are fewer than two earlier months) → title + info button → `SplitBar` → every category as a `BreakdownRow` (dot, name, % of total, amount, chevron), largest first, in the bar's order → "Uncategorized" and "Refunds" rows when there are any, not tappable, so that the list adds up to the header. A row opens its detail screen (below).
  - **Tags** (preferred): title + info button → `SplitBar` → every tag as a `BreakdownRow` (dot, name, % of total, transaction count, amount, chevron). From the eighth on they share the bar's last part. Spending only; a tag that also has savings adds "Savings: X" to its meta line (tags with only savings are not listed); disclaimer at the end.
  - **Events**: every event as a `BreakdownRow` (name, dates, total cost, chevron), latest first, those without dates last. Opens the event detail.
  - In the current month, the previewed wishes add a last part to the `SplitBar` of Categories and Tags, and "+X" under the amount of the rows they belong to; one without spending yet gets a row too, not tappable. Figures, percentages and comparisons stay the real ones. Details and Events don't show them.
  - Loading spinner, `ErrorRetry` on failure and `EmptyState` go under the header.
- **Detail screens** (`analytics/analytics_detail.dart`, pushed as real `CupertinoPageRoute`s so the OS back gesture pops one level). Shared structure: `AppTopBar` with a back button and the item's name, no gear → `DetailSummary` (big total, "Spent · month", "N transactions · avg X", savings line when present) → "Month by month" (average of the finished months + `MonthBars`; tapping a month shows the detail of that one in place) → optional breakdown → "Transactions" header with count → `TransactionsByDay` (the shared day headers with what was spent that day + cards of `ExpenseRow`s; tap opens the transaction in the entry screen, and saving refreshes analytics).
  - **Category detail** (`CategoryDetailScreen`, any depth): the path from the root above the summary when it is a subcategory; breakdown = "Subcategories" as `BreakdownRow`s, only when it has subcategories with spend; tapping one pushes another category detail. Transactions = the whole subtree's expenses of the month.
  - **Tag detail** (`TagDetailScreen`): breakdown = "By category" as `BreakdownRow`s (expense-type spend per category, uncategorized grouped apart; not tappable). Transactions = every transaction carrying the tag that month.
  - **Event detail** (`EventDetailScreen`, in `analytics_sections.dart`): `DetailSummary` (total cost without savings, cost per day, savings if any) + out-of-range notice when needed + "Spend timeline" (`SpendTimeline`) + "Transactions" with `TransactionsByDay` of all the event's transactions.
  - **Budget detail** (`BudgetDetailScreen`, in `tracked_detail.dart`; opened from the Budgets tab): pencil to the editor in the top bar. `DetailSummary` (spent, "Spent · month" or the months of a range, "Limit of X, Y left/over/unspent") + `ThinProgressBar` + "Month by month" (monthly budgets only) + "By category" (only with several; not tappable) + "Transactions": exactly those the budget's figure adds up, refunds included when they count. In months before a monthly budget existed there is no limit nor bar. Live.
  - **Goal detail** (`GoalDetailScreen`, same file and origin): pencil to the editor in the top bar. `DetailSummary` (saved, "Saved since date", "Target of X, Y to go/reached") + `ThinProgressBar` + "By category" (only with several) + "Transactions": the savings that count, since the goal was created. Live.
- **Shared chart widgets** live in `widgets/charts/` (`month_bars.dart`: `MonthBars`, one bar per month; `split_bar.dart`: `SplitBar`, a whole cut into its parts, without touch; `breakdown_row.dart`: `BreakdownRow`; `spend_timeline.dart`: `SpendTimeline`, running total by date with the first and last dates below and a readout on touch; `analytics_widgets.dart`: `StatInfoButton`).
- **Info button** (`StatInfoButton`): small "i" beside a section's title or an event's total. Tap opens a bottom sheet (`showStatInfoSheet`, drag handle, `isScrollControlled`) with a plain-language explanation and an optional example widget.

### Settings (`settings_screen.dart`)
"Manage" tab: the data transactions are classified with.
- **Header**: `AppTopBar` title + gear (→ Account hub).
- **Body**: scrolling grid of `HubTile` boxes. First, Recurring across the whole width, saying under its title how many occurrences wait to be confirmed, when any. Below, two columns: Categories · Tags, Tag groups · Payment methods, Events · Projects. Three columns when wide (landscape, tablet), one with very large text. The boxes of a row are equally tall and grow with their text.

### Account (`account_screen.dart`)
Settings hub, pushed over the shell from the header gear.
- **Header**: `AppTopBar` "Settings" with a back button, no gear (same header on its three pages, with their own title).
- **Body**: `ListView` of `HairlineListTile` rows without a card: Profile (line below: what it holds), Export (formats), Backup (date of the last automatic copy, or a warning when the last attempt failed; nothing while they are off).

### Investments (`investments/investments_screen.dart`)
Pushed over the shell from the header of any tab.
- **Header**: `AppTopBar` title with a back button, no gear.
- **Body**: `DetailSummary` (total value, put in, gain), then one row per investment: name and value; put in and gain; interest not paid yet, when any. `EmptyState` with a hint when there are none.
- **FAB**: "+ Add" → Investment entry. A row opens its detail.

### Investment detail (`investments/investment_detail_screen.dart`)
- **Header**: name, back button, pencil (→ Investment entry, which also deletes).
- **Body**: `DetailSummary` (value and where it comes from) → `SpendTimeline` of the value, from two points on → read-only `FieldRow`s: put in, gain, and interest earned and not paid yet when any → **Automatic calculation**: title with its switch, one row per interest rate (rate and kind, dates, periods, switch; a tap edits it), "+ Add interest rate". Turning it on without rates opens the rate form → **Notes**: contributions, noted values and the savings sent here, newest first; a tap edits the note or the transaction.
- **FAB**: "+ Add" → Investment note.

### Investment forms (`investments/investment_entry_screen.dart`, `investment_note_screen.dart`, `investment_rate_screen.dart`)
`EntryScaffold`, with a trash action when editing.
- **Entry**: put in so far (amount), name, since; only the name when editing.
- **Note**: Contribution/Value segments, amount, date, a line on what it does to the value.
- **Rate**: yearly rate (amount field with "%"), Starts, Ends (clearable), Worked out, Paid, Interest (simple/compound), a line explaining the choice.

### Expense entry (`expense_entry/expense_entry_screen.dart`)
Full-screen entry; opens by sliding up from the bottom, dismisses sliding down.
- **AppBar**: leading down-chevron (dismiss); trailing date `TextButton` ("Today, 25 Dec"; opens the calendar panel).
- **Body** Column:
  1. Expanded fields ListView, left-aligned: type selector (Expense · Income · Refund · Savings as tappable text; picking one swaps in the category picked under that type, if any; leaving Refund also clears the linked expenses) · big amount (`AmountInputField`, system numeric keyboard) · rows split by hairlines, without a card (field name left, value right, chevron): Description (typed in place, "Optional" hint) · Category · Payment method · Tags (names of the picked tags) · **Destination** (the investment the money goes to, optional) — savings only, once there is an investment · **Linked expenses (count)** — refunds only, hidden when confirming a recurring occurrence · one collapsed row **"Event, project and notes"** · **expenses with linked refunds (editing)**: read-only `AppCard` "Refunded: amount (count)" header + one row per refund (title, date, amount).
     - The collapsed row opens in place into Event · Project · multiline Notes field, and stays open. It starts open when any of them has a value, and opens by itself when "Next" reaches them.
  2. Missing-fields line (only after a save attempt, while required fields are empty): lists them by name, above the Save button.
  3. Action Row, always present, right above the panel (or the bottom inset when closed): "Save", plus "Next" beside it in the tags, destination, event, project and linked-expenses steps.
  4. `BottomActionPanel`: `CalendarPanel` (shared month nav + 7-col day grid), `CategoryPickerContent`, `SimplePickerContent`, `TagPickerContent`, or `ExpenseLinkPickerContent` (title + multi-select checkbox list of the expenses of the refund's month — title, date, amount — plus any already-linked expense from another month so it can be unchecked; empty-month message).
- Refund links (BL-071): a refund can link to several expenses, all from its own month. A save that breaks the same-month rule, or changes the type of an expense with linked refunds, is blocked with a warning toast.
- "Save" is always enabled; with required fields (amount, category, payment method) empty it opens the first one instead of saving.
- The description is optional: without one, lists title the transaction with its category (or its type) and drop the category line.
- Event and Project are optional: once picked, their picker starts with a "None" row that clears them.
- A picker with nothing to list says which Manage section creates its items.
- A blank new transaction starts with the favorite payment method preselected (not when editing or when seeded from a recurring).
- Tapping a field row opens its panel; the row stays marked and is scrolled into view while the panel is open. Moving on to the next step swaps the panel's content without closing it. Saving closes the screen with a toast naming the amount and the category. "Next" auto-advances through amount → description → category → payment method (skipped when one is already picked) → tags (blank new entries only, while none is picked), then waits. From the tags on, the "Next" button leads through destination (savings) → event → project → linked expenses (refunds) → notes, whether or not something was picked or was already filled; picking an event on a blank new entry also moves on to an empty project, and picking a project closes the panel. Skips fields with nothing to pick. Pops `true` on save.
- Can be opened pre-filled from a `ExpenseSeed` (recurring "edit & confirm" flow, or a wish that was bought): all fields hydrated, amount field is not auto-focused. From a wish it also starts with the favorite payment method, and saving archives the wish.

### Budget entry (`budget_entry/budget_entry_screen.dart`)
Full-screen entry (`EntryScaffold`); opens by sliding up from the bottom, dismisses sliding down.
- **Title**: "New budget" / "Edit budget".
- **Fields**: "Limit" + amount · `FieldRows`:
  - Name, typed in the row.
  - Tracks (category, tag, project or event); picking one goes on to which.
  - The category, tag, project or event itself, named after what is tracked.
  - Category/tag: Period (monthly or range); a range adds From and Until, and picking it goes on to them.
  - Project/event with dates: read-only From and Until, plus a caption saying they come from it. Without dates: a warning that it needs them, which blocks the save.
- **Panels**: `SimplePickerContent` (tracks, period, tag, project, event), `CategoryPickerContent` (with `allowBranches`: a parent category can be budgeted as a whole), `MonthPickerContent`.
- Edit: only the limit and the name change; the other rows are read-only.
- New budget: amount field is focused first; the keyboard's "Next" moves amount → name. Pops `true` on save.

### Goal entry (`goal_entry/goal_entry_screen.dart`)
Full-screen entry (`EntryScaffold`); opens by sliding up from the bottom, dismisses sliding down. Creates/edits a savings goal.
- **Title**: "New goal" / "Edit goal".
- **Fields**: "Target" + amount · `FieldRows`: Name (typed in the row), Savings category (read-only in edit), Deadline ("No deadline" placeholder; clear button when set).
- **Panels**: `CategoryPickerContent` (ahorro tree), `CalendarPanel` (deadline).
- New goal: amount field is focused first; the keyboard's "Next" moves amount → name. Category + currency lock after creation; only name/target/deadline stay editable. Pops `true` on save.

### Wish entry (`wish_entry/wish_entry_screen.dart`)
Full-screen entry (`EntryScaffold`); opens by sliding up from the bottom, dismisses sliding down.
- **Title**: "New wish" / "Edit wish".
- **Links**, first: one row per link (tap opens it in the browser, ✕ removes it), or a text field with a "Paste" button while there is none. A line under them: looking for details, what was filled in, or why nothing was. The page fills in only what is still empty: title, price (in the profile's currency), description and photo.
- **Photo** beside "Price" + amount and an "Add photo"/"Change photo" button; the photo itself does the same. "From a link" opens a text field with a "Use" button below.
- `FieldRows`: Title (required, typed in the row) · Description (typed) · Category (clear button when set) · Tags · "Another link" (once there is one; brings the link field back) · "Preview" switch (disabled, saying why, without a price; absent on bought wishes).
- **"I bought it"** (editing): opens the expense entry pre-filled; saving there archives the wish and closes this screen. On a bought wish, "Back to the list" instead; its expense stays.
- **Panels**: `SimplePickerContent` (where the photo comes from: this phone, a link, the page's own when there is a link; or remove it), `CategoryPickerContent` (expense tree), `TagPickerContent`.
- Nothing is focused on opening, so that "Paste" is at hand. Pops `true` on save.

### Recurring entry (`recurring/recurring_entry_screen.dart`)
Full-screen entry (`EntryScaffold`); opens by sliding up from the bottom, dismisses sliding down. Creates/edits a recurring-transaction template. Every field editable in both new and edit modes.
- **Title**: "New recurring" / "Edit recurring".
- **Fields**: `TypeTabs` · amount · `FieldRows`: Description (typed in the row), Schedule (monthly, weekly or yearly), Starts, Ends ("No end date" placeholder; clear button when set), Category, Payment method, Tags (names), and "Event, project and notes", which a tap swaps for the Event and Project rows and the notes. They show from the start when any is filled.
- **"Next"** beside "Save" in the tags, event and project steps: leads through tags → event → project → notes, skipping fields with nothing to pick. Picking an event on a new template also moves on to an empty project; picking a project closes the panel.
- **Panels**: `CalendarPanel` (start/end date), `CategoryPickerContent`, `SimplePickerContent` (schedule, payment method, event, project), `TagPickerContent`.
- New: amount field is focused first; the keyboard's "Next" moves amount → description. Save requires amount > 0 + non-empty description + end date not before start. Pops `true` on save (then materializes any already-due dates).

### Settings › Recurring (`recurring/recurring_screen.dart`)
- **Header**: `AppTopBar` title "Recurring" with a back button, no gear. Selection mode (long-press a template): "N selected", X (clear), trash (delete-confirm).
- **FAB**: "+ Add" → RecurringEntryScreen (new). Tap, or drag up to interactively pull it up from the bottom.
- **Body** `ListView`, two stacked sections of rows without cards:
  - **Pending** (only when occurrences await confirmation): "Pending" header with a "Confirm all" TextButton when >1, then one `_PendingRow` per occurrence — description over due date, signed amount, and below them Skip / Edit / Confirm. Confirm → creates the real transaction; Edit → opens the seeded `ExpenseEntryScreen` (saving there confirms the occurrence); Skip → discards. Actions show a toast; a row's actions (and "Confirm all") are disabled while one is in progress. "Confirm all" is all-or-nothing and shows an error toast on failure.
  - **Templates**: "Templates" header, then one `_TemplateRow` per template (name + signed amount, over frequency + next date, "Paused", or "Finished" once past its end date; trailing active switch — for a finished template, a "Reactivate" TextButton that opens the editor to extend the end date). Tap = edit; long-press = select. `EmptyState` when none.

### Account › Backup (`settings/backup_screen.dart`)
- **Body** `ListView` of `HairlineListTile` rows without cards, in two groups split by a hairline:
  - **By hand**: "Export backup" (spinner trailing while it is made) + "Restore backup", plus "Undo restore" (with the date of the saved copy) only when a pre-restore copy exists. Export → share sheet; Restore → file picker + destructive confirm + toast (the current data is saved first); Undo restore → destructive confirm, then restores the data from before the last restore.
  - **Automatic** (Android only): "Automatic backups" (trailing `AppSwitch`; turning it on without a folder opens the system folder picker) and, only while on: after a failure, "The last attempt failed" (tap → retry); "Folder" (line below = folder name; tap → picker); "Last copy" (date or "None yet", not tappable). Hint text at the end. A failed daily copy also shows an error toast on the current tab, once per session.

### Account › Export (`settings/export_screen.dart`)
- **Body** `ListView`: `FieldRow`s From · To (calendar dialog; an inverted range is swapped, with a toast) · Type (`showChoiceSheet`: All / Expense / Income / Refund / Savings), split by hairlines · how many transactions match · full-width "Export CSV" and "Export PDF". Both are disabled when nothing matches; the pressed one shows a spinner while busy.
- Both exports build rows → share sheet. The CSV adds a last "Linked expenses" column (a refund's linked expenses as "date title", `; `-separated); the PDF doesn't.

### Account › Profile (`settings/profile_screen.dart`)
- **Body**: `ListView` of `HairlineListTile` rows without cards, the current value under each name: Language and Theme (→ `showChoiceSheet`), Category icons and Haptics (trailing `AppSwitch`), Currency (read-only).

### Settings catalogs — shared `CatalogScaffold` + `EntityListTile`
Applies to Categories, Tags, Tag groups, Payment methods, Events, Projects.
- **Header**: `AppTopBar` with a back button and the title, no gear. While selecting: X (clear), "N selected", trash.
- **Body**: loading spinner, centered `EmptyState`, or the list.
- **FAB**: "+ Add" → the form sheet for a new item; hidden while selecting.
- **Row** (`EntityListTile`): `EntityAvatar` (emoji or initial, over the item's color; `CategoryMark` on Categories), name, optional line below.
  - **Tap** = edit in the form sheet; on Categories, go down a level (chevron).
  - **Long-press** = start selecting with this row checked. The avatar swaps to a checkbox and a tap toggles it; reorderable lists show a drag handle, and Categories also an edit pencil. Unchecking the last row ends the selection.
- **Delete**: one confirm dialog for the selection. It names the item when it is only one, and says what goes with it: the budgets that will be deleted, or else what happens to its transactions.
- **System back**: clears the selection; else goes up a category level; else leaves.
- **Form sheets** (`FormSheet`: title, Name, the other fields, full-width "Save" that stays above the keyboard and is disabled without a name). The keyboard opens by itself for new items only.
  - `showEntityFormSheet`: live avatar preview beside Name · Icon · "Favorite" switch (payment methods) · Color swatches (categories, tags; tapping the picked one clears it). Categories have no Icon field but a grid of icons after the colors (tapping the picked one goes back to the initial), hidden while category icons are off. Tag groups: Name only.
  - `showEventProjectFormSheet`: Name · Description · Start date and End date rows (calendar dialog; a set date has a clear button; the end can't be before the start).

### Settings › Events / Projects (`settings/events_screen.dart`, `settings/projects_screen.dart`)
Catalog; the line under the name = its dates, then its description. Not reorderable.

### Settings › Categories (`settings/categories_screen.dart`)
- **Root**: title "Categories" and, above the list, `TypeTabs` (Expense · Income · Refund · Savings, the entry screen's text tabs) switching which type's tree is shown; disabled while selecting.
- **Inside a category**: its name as the title, an edit pencil in the header, and the path from the root above the list from the second level on. Reorderable.
- FAB hidden at depth ≥ 3 (max 3 levels). New categories go to the shown type's tree.

### Settings › Tag groups (`settings/tag_groups_screen.dart`)
Catalog, reorderable. "Ungrouped" can only be moved: it can't be edited or selected. Deleting a group moves its tags to Ungrouped.

### Settings › Payment methods (`settings/payment_methods_screen.dart`)
Catalog, reorderable; the favorite row shows a star. At most one favorite: turning it on for one method moves it there; deleting the favorite clears it. Deleting every remaining method is refused with a warning toast (at least one must stay).

### Settings › Tags (`settings/tags_screen.dart`)
Catalog with one section per tag group: header row (group name + "+" to add a tag to it) above its reorderable rows, or a line of text when it has none. Selection spans groups. No FAB.

---

## Cross-screen patterns
- Tab screens (Dashboard, Transactions, Budgets, Analytics, Settings) have no Material `AppBar`; they render a shared in-body `AppTopBar` (month pager or title + settings gear) and, where they create, a `FloatingActionButton`. Entry screens still use a real Material `AppBar`. The Settings catalogs and Recurring use the same `AppTopBar`, with a back button instead of the gear, and so do the Account screens.
- Selection mode (multi-delete) on Dashboard, Transactions, Budgets (its three tabs), Recurring and the Settings catalogs swaps `AppTopBar` contents (count + clear + delete). On Dashboard/Transactions the delete confirmation also says how many linked refunds will be left unlinked, when any.
- Entry screens (expense/budget/goal/wish/recurring) use the in-screen `BottomActionPanel` + embedded pickers (amount via `AmountInputField` + system keyboard), not modal sheets, all framed by `EntryScaffold`. "Save" is always enabled: with something missing it names it above the button and opens the first missing field. The Transactions list uses a true modal filter sheet.
- Entry screens closing with unsaved changes (any field differing from its loaded/initial value) via the down-chevron, swipe down, or system back show a destructive "Discard changes?" confirm dialog (Cancel / Discard) first; without changes they close directly. A failed save shows an error toast and keeps the screen open.
