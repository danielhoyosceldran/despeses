# Style

Visual-style reference for the whole app: color, typography, shape, elevation,
motion and per-component treatment. Structure/layout lives in `LAYOUT.md` — this
file is style **only** (the "how it looks", not the "what's on screen").

> Keep this file current: whenever you change a visual token, a theme entry, or
> the styling of a shared widget/component, update the matching section here in
> the same change. See CLAUDE.md.

The design is **calm and flat**, with a character of its own: plain background,
bold ink figures, space instead of boxes, and one brand hue, **forest green**,
for actions. Buttons are flat. Light and volume belong to the Dashboard's green
hero and to the **canut figures** (tubes, coins, balls: a "canut" is the little
tube coins were kept in). Each section is getting a header color: green on
Dashboard, **honey** on Budgets, **sky** on Analytics; the rest are still plain. Categories carry their
own color and shape. Red is only for warnings and exceeded limits.

Everything is theme-aware (light + dark). Colors are read through
`ThemeExtension`s via `context.appColors` / `context.semanticColors`, never by
branching on brightness at the call site.

---

## 1. Color — `lib/core/theme/app_colors.dart`

### 1.1 `AppColors` (neutral UI roles)

| Field | Role | Light | Dark |
|---|---|---|---|
| `bg` | scaffold background | `#FFFFFF` | `#0F1311` |
| `surface` | cards, sheets, nav, dialogs | `#FFFFFF` | `#161B18` |
| `surfaceAlt` | muted fill base | `#ECEEED` | `#252C28` |
| `border` | full hairline (sheet frame) | `0x1A000000` (black 10%) | `#2D3530` |
| `divider` | border at 50% | `0x0D000000` (black 5%) | `0x802D3530` |
| `text` | foreground (ink) | `#14171A` | `#F4F5F6` |
| `textMuted` | secondary text | `#666C73` | `#A3AAA6` |
| `textDisabled` | disabled / drag handle | `#ADB3B0` | `#747C78` |
| `accent` | forest green as **text, icon, mark** | `#1F5C40` | `#6FC497` |
| `accentFill` | forest green as a **flat fill** | `#1F5C40` | `#2C7450` |
| `onAccent` | content on `accentFill` | `#FFFFFF` | `#FFFFFF` |
| `shadow` | sheet shadow | `0x1F000000` (12%) | `0x99000000` (60%) |

- Never put `onAccent` on `accent`, nor use `accentFill` for text: in dark they
  are different greens so that both stay readable.
- `border` stays **translucent** (real alpha) in light so the 50% hairline reads
  over any surface — do not flatten it against a solid color.
- **`AppColors.onForest`** — the same roles for content on the green hero, in
  both themes: white text, `#D5E6DB` muted, translucent white fills.
- **`AppColors.onHoneyLight` / `onHoneyDark`** — roles for the Budgets header:
  ground `#F6D48C` / `#4D3910`, text `#3A2806` / `#FFF0CF`, muted `#654A12` /
  `#E3CD9A`. `surfaceAlt` is the tab track and `surface` the chosen tab.
- **`AppColors.onSkyLight` / `onSkyDark`** — roles for the Analytics header:
  ground `#C3DAF3` / `#1A3350`, text `#0E2A47` / `#E6F0FB`, muted `#33506E` /
  `#B0C6DD`. `accent` (`#2F6FBA` / `#8FC1F7`) is the selected month's coins and
  `textDisabled` (`#F1F7FD` / `#4F6F92`) the other months'.
- Content on a colored header takes its theme from `AppTheme.onHero`.

### 1.2 Helpers (on `AppColors`)

- `borderSoft` → `border` at 50% alpha. The default divider for card outlines,
  row separators, stat tiles, transaction rows, inputs.
- `mutedFill([opacity = 0.3])` → `surfaceAlt` at the given alpha. Used at **0.30**
  (stat tiles, form fields), **0.50** (segmented track, search pill), **0.80**
  (active nav pill).

### 1.3 Semantic colors — `AppSemanticColors`

| Field | Light | Dark | Notes |
|---|---|---|---|
| `income` | `#1F6B47` | `#6FC497` | money coming in |
| `expense` | `#C93A2E` | `#FF7A6B` | destructive and missing-field cues, **not** amounts |
| `refund` | `#9A6700` | `#E5B45C` | **fallback only** |
| `savings` | `#4A6B7C` | `#93B5C6` | `ahorro` type — money set aside, not spent |
| `over` | `#C93A2E` | `#FF7A6B` | over-budget bar/percentage |

Amount color by type: `context.amountColorForType(type)` → income = green,
savings (`ahorro`) = slate, expense and refund = ink (`text`).

`AppStripColors` holds the month strip's stretches on the hero: spent (white
30%), savings (white 58%), over (`#FFB4A8`), empty (white 12%). What is left is
a white-to-mint vertical gradient.

### 1.4 Chart palette — `AppDataColors` (`context.dataColors`)

| # | Light | Dark | |
|---|---|---|---|
| 1 | `#1F7D4F` | `#35A06B` | green |
| 2 | `#CC8010` | `#C9822B` | ochre |
| 3 | `#3E74B8` | `#4F8AD8` | blue |
| 4 | `#C4553B` | `#C24E38` | brick |
| 5 | `#8FA32B` | `#96A62C` | olive |
| 6 | `#8A5AA8` | `#8B5FBE` | violet |
| 7 | `#D4749A` | `#D67EA2` | pink |
| rest | `#ADB3B0` | `#747C78` | neutral, shared from the eighth on |

Used **only** for the parts of a breakdown (tags), their dots, and categories
without a color of their own — never as a UI surface fill or as
text. Assigned in this order and never cycled: neighbours in the bar stay
apart for colour-blind readers in this order only, so re-validate before
changing or reordering a step.

### 1.5 Chip fills

- `iconChipBackground(color)` → data color at **10%** (icon-chip background, icon
  in full color). E.g. income chip = emerald @10% behind an emerald icon.
- `pillBackground(color)` → color at **15%** (selection/chip UI treatment).

---

## 2. Typography — one family (`app_theme.dart`)

**Inter** for everything, weights 400/500/600/700. Hierarchy comes from size and
weight, not from a second face. `letterSpacing` is 0 on UI text and negative on
big figures. No uppercase labels.

### 2.1 `appDisplay(colors, {required fontSize, fontWeight = w700, color})`
`letterSpacing −0.03 × size`, `height 1.0`, **tabular figures**. The single
source for every money/headline style — use it directly for amounts that aren't
a named `TextTheme` slot.

### 2.2 Labels
- `appSectionStyle(colors)` — 17 w700 ink: title of a stretch of a list (a day,
  a section).
- `appHeaderStyle(colors, {fontSize = 14})` — w500 `textMuted`: small label above
  a field or beside a figure.

### 2.3 `TextTheme`

| Slot | Size / weight | Use |
|---|---|---|
| `displayLarge` | 48 w700 | hero figure, entry amount |
| `displayMedium` | 40 w700 | unused for now |
| `displaySmall` | 34 w700 | amount hero / big totals |
| `headlineMedium` | 28 w700 | unused for now |
| `headlineSmall` | 22 w700 | `AppTopBar` title and month |
| `titleLarge` | 20 w700 | display section titles |
| `titleMedium` | 17 w500 h1.5 | selection count, field labels |
| `labelLarge` | 16 w600 h1.35 | row/tile titles, row amounts |
| `bodyLarge`, `bodyMedium` | 16 w400 h1.5 | body text |
| `bodySmall` | 14 w400 h1.5 muted | subtitles / secondary |
| `labelSmall` | 12 w500 muted | small labels |

Every amount carries tabular figures. `AmountText` sets the decimals smaller and
muted, except with `quietDecimals: false` (hero).

---

## 3. Shape, radii & borders — `app_dimens.dart`

| Token | Value | Use |
|---|---|---|
| `radiusCard` | 16 | cards, inputs, ink and tint of rows |
| `radiusPanel` | 24 | large panels (`AppCard.large`), section preview |
| `radiusBudget` | 12 | budget card (slightly tighter) |
| `radiusSheet` | 40 | top corners of bottom sheets / `BottomActionPanel` |
| `radiusButton` | 18 | buttons, FAB, nav pill |
| `radiusHero` | 28 | bottom corners of the green hero |
| `radiusPill` | 100 | search pill, icon buttons, progress bars, chips, avatars |

Segmented control uses a bespoke radius **14** (container). Nav pill uses
`radiusButton` (18).

Borders: **hairline `borderSoft` (border/50)** is the default divider — card
outlines, settings row separators, nav bar top edge. Transaction rows have
none. Full `border` only on the sheet top edge. Input focus = 1.5px
`accent` ring.

### Spacing scale — `AppSpacing`
`xs 4 · sm 8 · smMd 12 · md 16 · lg 24 · xl 32 · xxl 48 · xxxl 64`. Space is the
primary separator; borders appear only where space alone isn't enough.

`fabClearance 96` (56 FAB + 16 Scaffold margin + 24 gap) is the bottom padding
of every scrollable list on a screen with a FAB, so the last item can scroll
clear of the button.

### Shadows — `AppShadows`
One soft shadow, reserved for things that move over the page. Buttons, FAB
included, have none:
- `card` — blur 24, offset (0, 8): the Analytics section preview.
- `sheet` — blur 40, offset (0, −8): bottom panels and the add sheet.
All use `colors.shadow` (pre-baked opacity per theme).

---

## 4. Component themes (`app_theme.dart` `_build`)

- **Global**: Material 3, `scaffoldBackgroundColor = bg`, `fontFamily = Inter`,
  no splash (`NoSplash` + transparent highlight), `dividerColor = divider`.
- **AppBar**: transparent, no elevation, `foregroundColor = text`, status bar icons to match the theme (only entry
  screens and pushed sub-screens still use a Material AppBar; tab screens use the
  in-body `AppTopBar`).
- **Card / Dialog**: `surface`, elevation 0, radius 16 (card) / 16 (dialog).
- **Bottom sheet**: `surface`, elevation 0, drag handle in `textDisabled`, top
  radius 40.
- **Bottom nav** (`_NavBar`) — active icon and label in ink, the rest
  `textMuted`; labels Inter 11 (w700 active / w500), shrunk to fit and capped at
  1.15× text scale; icon 22; pill `mutedFill(0.8)` behind the active one.
- **Input**: filled `mutedFill(0.30)`, no border, focus 1.5px `accent` ring,
  radius 16, hint in `textMuted`. On the transaction entry the label never
  floats (`FloatingLabelBehavior.never`): with no border it would straddle the
  field's top edge.
- **FilledButton** (primary): **flat** `accentFill` / `onAccent`, height 56, no
  shadow, gradient or highlight, 17 w700, radius 18.
- **TextButton**: `accent` foreground.
- **SegmentedButton**: track `mutedFill(0.5)`, selected segment
  `pillBackground(accent)` like a selected chip, text Inter 14 w500, active `text` / inactive `textMuted`, container radius 14.
- **Track cell** (budget entry Tracks 2×2 grid): 48-high toggle, `radiusBudget`
  (12); selected = `accentFill` fill + border + `onAccent` w600 text,
  unselected = `surface` fill + `border` + `text` w400; disabled `textDisabled`.
  Selection transition `animFast`/`animCurve`.
- **Chip**: `surfaceAlt` bg, selected `pillBackground(accent)`, pill radius, no
  border, label Inter 14 w500.
- **Switch** (`AppSwitch`): custom pill toggle (not Material `Switch`). Track
  46×28 `radiusPill`; fills `accentFill` on / solid `textDisabled`
  off, so it is still seen on a plain background. Thumb 22 circle
  (`onAccent` on / `surface` off) with a soft `shadow` drop, slides via
  `AnimatedAlign`+`AnimatedContainer` (`animFast` / `animCurve`). Disabled →
  50% opacity. Tick routed through `HapticsService`.
- **SnackBar**: `surfaceAlt`, radius 16, elevation 0, text Inter 14.
- **ProgressIndicator**: `accent` on `surfaceAlt` track.
- **FAB**: **flat** `accentFill` / `onAccent`, radius 18, no shadow; label 16
  w700 when extended. Scale-on-press comes from the wrapper.

---

## 5. Shared-widget styling

- **`AppCard`** (`app_card.dart`) — `surface`, hairline `borderSoft`, radius 16.
  `AppCard.large` = radius 24 (large panels). No shadow by
  default (hairline carries it). Children are only clipped to the rounded corners
  when `clip: true` (edge-drawing lists/ink); otherwise no clip, so inset content
  near a corner is never sliced.
- **`AppTopBar`** (`app_top_bar.dart`) — in-body header, `SafeArea` top,
  content height 48. Month and title: `headlineSmall`, sentence
  case. On the Dashboard it takes the `onForest` roles.
- **`TopBarCircleButton`** — circular header action. Ghost: transparent,
  `text` icon 20, 44 across. Optional `color` override (e.g. `accent`
  when a filter is active).
- **`SearchField`** (`search_field.dart`) — `mutedFill(0.6)`, radius 16,
  min height 48, `search` icon 20 muted, `bodyMedium`, the themed focus ring;
  clear button: ghost `circleX` 18 muted.
- **Archive toggle** (Budgets) — ghost `archive` `TopBarCircleButton`, `accent`
  while the archived rows show; their title is `appSectionStyle`.
- **Filter chips** (Transactions) — "This month" tonal green with a check when
  on; filters in use on `surfaceAlt`, ink, `x` 16 muted.
- **Results header** — net in `appDisplay` 34, ink whatever its sign, over the
  count in `appHeaderStyle`.
- **Filter sheet** (`ExpenseFilterSheet`) — title `headlineSmall`; field labels
  `appHeaderStyle`; date bounds dressed as the themed inputs (`mutedFill(0.30)`,
  radius 16, min height 56). Collapsible rows like the entry field rows: min
  height 56, 1px `divider` above, name `textMuted`, selection `labelLarge`
  (`textMuted` when "Any"), chevron 16 turning in `animFast`. Categories are
  compact `CheckboxListTile`s in `bodyMedium`, 24 per level.
- **Entry field row** (transaction entry) — no card; min height 56, padding
  `sm`. Name in `bodyMedium` `textMuted`, value in `labelLarge` aligned to the
  end (2 lines, ellipsis), chevron 16 `textMuted`. Rows split by 1px `divider`
  inset `sm`. The row whose panel is open fades to `mutedFill(0.8)`, radius 16.
  The description is typed in the row itself, without a fill.
- **Entry amount** — 48 in ink whatever the type, currency at 55% `textMuted`.
- **Category picker** (`CategoryPickerContent`) — header 56 high, centered
  `titleMedium`, ancestors `textMuted`, back arrow 20. Rows min height 48,
  padding `md`/`sm`, name `bodyLarge`, check 18 `accent`, chevron 16
  `textMuted`; split by 1px `divider` inset `md`.
- **Entry secondary button** ("Next" beside "Save") — outlined, hairline
  `border`, `text` label in `titleMedium`, height 56, radius 18, at least
  96 wide; "Save" takes the rest and keeps the only green fill.
- **Type tabs** (`TypeTabs`, transaction entry and Categories) — `labelLarge` w700, selected in ink, the rest
  `textMuted` (color fades in `animFast`); `smMd` vertical padding as touch
  target.
- **`ThinProgressBar`** (`thin_progress_bar.dart`) — 6px tall, track
  `surfaceAlt`, solid `fillColor` (data color / `over` when over budget),
  rounded-full.
- **Transaction row** (shared `ExpenseRow`, used by the dashboard, the
  transactions list and the analytics details) — no box; min height 60, padding
  `sm`, tint `mutedFill(0.7)` radius 16 when selected. Title `labelLarge`,
  category below in `bodySmall`. Signed amount in `labelLarge` tabular via
  `amountColorForType` (income and refund `+`, expense and savings `-`).
- **Green hero** (`ForestSurface`, `forest_surface.dart`) — three plain
  gradients, no blur: ground `#1F5C40 → #12402B`, a light from the top right
  (`#2F6F50`), and one soft diagonal reflection (white 8% at its peak). The light
  belongs to the screen: the top bar and the hero paint slices of one surface,
  which stays still while months slide over it. Same in both themes. Status bar
  icons are light on it.
- **Hero figure** — `appDisplay` 48, white, or `AppStripColors.over` when the
  month is overspent. Caption `bodySmall`. Spent and Savings: 8px dot in their
  stretch's color, `bodySmall` label, `labelLarge` amount.
- **`MonthStrip`** (`month_strip.dart`) — 20px tall, stretches radius 5, 3px
  apart, `AppStripColors`.
- **`TargetRow`** (`target_row.dart`, Budgets and Goals) — no box, padding 8/12,
  8 between rows, selected on `mutedFill(0.7)`. Name and figure `labelLarge`,
  detail, caption and note `bodySmall`, all money tabular. Bar in its category's
  color (`accent` without one); note `bodySmall`, `over` when a projection passes
  the limit;
  bar, figure and caption turn `over` when exceeded. Once a goal is
  reached, bar, figure and caption turn `savings`.
- **`SectionSurface`** — flat section color, bottom corners `radiusHero` 28 at
  its end. Budgets summary on it: `appDisplay` 34, caption `bodySmall`.
- **Canut figures** (`canut_art.dart`, images in `assets/figures/`) — 3D renders
  of enamelled tubes with gold bands, struck gold coins and glossy tokens, under one
  studio light from the top left. Ivory tube on the green hero, green one in empty
  states, glass ones on Budgets. Same images in both themes, with their own soft
  shadow. Never draw new ones by hand: add a scene to `tool/figures/` and run
  `python tool/figures/render.py`, so all share material and light.
- **Tinted figures** — tokens and category shapes are a white matte image multiplied
  by the color, plus its untinted reflections (`*_shine`) on top.
- **`CanutTubes`** — tokens in the category's color or `over`. They drop in once,
  one after another, 900ms in all (at once with animations off).
- **`CategoryMark`** — 40 square, `radiusMark` 12, its color at 15%. Emoji 20, or
  one of five 3D shapes at 32 in that color (pill, ring, arch, cube, flower).
  Without a color of its own, a top category takes `dataColors.series` by its place.
  Neutral: `surfaceAlt`, icon 18 `textMuted`.
- **`EmptyState`** with a figure — text `titleMedium`, hint `bodySmall`, centered.
- **Hub row** (`HairlineListTile`, Manage and Account) — min height 60, padding
  `md`/`sm`; bare icon 22 in ink, title `labelLarge` (up to 2 lines), below it
  `bodySmall` at height 1.35 (up to 4). A warning tints the icon or that line `over`;
  chevron 16 `textMuted`. No tinted square behind the icon.
- **Choice sheet** (`showChoiceSheet`) — title `titleLarge`, rows min height 56,
  padding `lg`; current option `labelLarge` with an `accent` check 20, the rest
  `bodyMedium`.
- **`FieldRow`** — min height 56, name `bodyMedium` `textMuted`, value
  `labelLarge` at the end, chevron 16 (or an 18 `x` when it can be cleared).
- **Export buttons** — CSV `accentFill`; PDF tonal (`pillBackground(accent)` /
  `accent`).
- **Catalog row** (`EntityListTile`) — no box or divider; min height 60, padding
  `sm`, `mutedFill(0.7)` radius 16 when selected. Name `labelLarge`, second line
  `bodySmall`. While dragged: flat `surfaceAlt`, radius 16.
- **`EntityAvatar`** — 40 circle, the item's color at 28% or `surfaceAlt`
  without one; emoji 20 or initial in ink `labelLarge` (never in the color). It
  doesn't grow with the text size.
- **Form sheet** (`FormSheet`) — title `titleLarge`, padding `lg`; labels above
  the fields in `appHeaderStyle`; fields on `mutedFill(0.6)`. Color swatches: 24
  dots in 48 targets, the picked one inside a 2px ink ring. Date rows as the
  entry field rows.
- **Recurring rows** — no box. Amounts signed and colored as in transaction rows;
  a paused or finished template in `textMuted`. Pending actions 44 high, label
  15 w600: Skip `textMuted`, Edit `accent`, Confirm tonal
  (`pillBackground(accent)` / `accent`).
- **Budget preview** (Dashboard) — no box; name `labelLarge`, percentage
  `bodySmall` tabular, `ThinProgressBar` in ink. Bar and percentage turn `over`
  when exceeded.
- **Recurring-due row** — `mutedFill(0.6)`, radius 16, min height 56,
  `labelLarge`, chevron 20 muted.
- **`PressableScale`** (`pressable_scale.dart`) — scale-on-press wrapper (0.95,
  120ms, easeOutCubic); wraps the FAB. Reacts to the raw touch, without waiting
  to know whether it is a tap.
- **Day-group header** — `appSectionStyle` label + signed day total (14 tabular,
  `textMuted`).

---

## 5b. Analytics charts (`widgets/charts/`)

Data-viz surface for the Analytics screen. Live color only on data; frames/UI
stay ink/neutral.
- No boxes: charts and rows sit on the background, aligned with the text (24).
- **Sky header** (`SpendingHeader`) — flat `onSky` ground, bottom radius 28.
  Figure `appDisplay` 40, scaled to 26 when folded; `bodySmall` label; comparison
  in `labelLarge` 14, in one line shrunk to fit (two lines with text over 1.3).
  More or less than before is never red or green: red is for exceeded limits.
- **`MonthStacks`** — the enamel token rendered for the tubes, stacked: 80 high,
  up to 38 wide, tinted. The last coin rests exactly at the amount, so a stack is
  as exact as a bar. Month names in `labelSmall`, the selected one bold. No amount:
  a 3px dash. In details, the category's color (`accent` for tags), the other
  months 65 % faded into `bg`.
- **`SplitBar`** — 16 high, outer radius 5, inner 2, 2px gaps, no part under 3px.
  Categories in their own color, tags in `dataColors`.
- **Lines against the average** — `bodySmall` caption; trend icon 20 muted, name and
  amount in `labelLarge`.
- **`BreakdownRow`** — padding 8; `labelLarge` name (1 line, ellipsis) and
  tabular amount; `bodySmall` meta and % (1 decimal under 10 %). Led by a 40px
  mark (categories, events) or a 10px color dot (tags), or with an ink
  `ThinProgressBar` below (details). 16px muted chevron when tappable.
- **`SpendTimeline`** — straight 2px `accent` line over an 8 % `accent` fill,
  hairline `border` baseline, `labelSmall` dates. Touch readout on `surfaceAlt`:
  `labelLarge` amount, `bodySmall` date.
- **`DetailSummary`** — `appDisplay` 34 total over an `appHeaderStyle` label and
  `bodySmall` lines; savings line in the `savings` color.
- **`DetailSectionHeader`** — `titleLarge`, min height 48, trailing count in
  `appHeaderStyle`.
- **Section menu** — rows 56 high, icon 20; current one in ink `labelLarge` with
  an `accent` check, the rest `textMuted`.
- **`StatInfoButton`** — `IconButton` (`info300`, 20px, `textMuted`,
  48×48 tap target) placed beside a stat's title. Opens `showStatInfoSheet`: a
  `showDragHandle`/`isScrollControlled` bottom sheet with `titleLarge`
  title, `bodyMedium` explanation, and an optional example widget below.

## 6. Iconography — lucide

`lucide_icons_flutter`, thin-line weight (the `*300` variants). Sizes: nav 22,
FAB 24, list/header icons 18–20, inline 16. Default tint `textMuted`; active /
primary `accent` (or `text`). Bottom-nav: Dashboard `house`, Transactions
`receipt`, Budgets `pieChart`, Analytics `barChart2`, Settings/catalog `layers`.
Header gear `settings`.

Favorite marker (`EntityListTile.favoriteLabel`, Payment methods): `star` 20,
tinted `accent`.

---

## 7. Motion

- **Route transition** (`_SlideFadeTransitionsBuilder`) — default theme
  transition, fade + horizontal slide (x 0.05→0), `easeOutCubic`. Overridden
  per-route by `go_router`'s `pageBuilder` for the cases below.
- **Settings/Account push** (`slideFromRightPage`, `core/navigation`) — full
  horizontal slide (x 1→0) in 280ms `easeOutCubic` / out 240ms `easeInCubic`,
  slides back out to the right on pop. Used for every `/settings/*` and
  `/account/*` child route (Categories, Tags, Tag groups, Payment methods,
  Events, Projects, Recurring, Profile, Export, Backup).
- **Account hub push** (`topDownPage`, `core/navigation`) — full vertical
  slide (y −1→0) in 320ms `easeOutCubic` / out 260ms `easeInCubic`, slides back
  out upward on pop. Used for `/account` (opened from the header gear).
  Dragging the header gear down past a 48px threshold (or a downward fling
  ≥600px/s) triggers the same push (`medium` haptic on drag start); the gear
  icon itself trails the finger slightly (`Transform.translate`, ×0.3, capped
  64px) for a light preview of the pull.
- **Edit entry route** (`bottomUpRoute`) — full vertical slide (y 1→0), in
  320ms `easeOutCubic` / out 260ms `easeInCubic`; dismisses back down. Used when
  editing an existing expense/budget (tapping a list row).
- **Interactive add sheet** (`DragUpAction`, shown via an `OverlayEntry` — not a
  pushed route, because pushing mid-drag cancels the gesture) — the add FAB is
  the motor. FAB and sheet derive from **one value**, the open fraction, and
  follow the finger 1:1 from the first pixel (`medium` haptic on drag start).
  Letting go past 72px opens it; a fling of ≥700px/s decides by its direction.
  Release continues at the finger's speed on a critically damped spring
  (stiffness 420), the same one for tap and close. Touching the FAB's place while
  they go back holds them. The page is built on touch down and a drag frame only
  moves layers, without rebuilding; the keyboard waits until the sheet has
  settled (`SheetOpening.whenOpened`). Instant with reduced motion.
- **Month strip** — on new amounts the stretches settle (~600ms `easeOutExpo`),
  then a glint crosses what is left (1100ms in all). Still with reduced motion.
- **Tab switch** (`app_shell`) — `AnimatedSwitcher` 280ms, slide (0.06→0) + fade,
  in `easeOutCubic` / out `easeInCubic`.
- **Nav pill** (`app_shell` `_NavBar`) — `AnimatedPositioned` pill
  (`mutedFill(0.8)`, radius 18) slides behind the active tab, 300ms easeOutCubic.
- **Dashboard hero collapse** (`_HeroHeaderDelegate`) — a pinned
  `SliverPersistentHeader` whose `shrinkOffset` maps 1:1 to `t` (0→1). The figure
  goes from 48 to 28, laid out once at full size and *scaled* from the top left,
  never by animating `fontSize`; everything under it fades out over the first
  half and is covered. Extents grow with the system font size (`_HeroMetrics`).
  The scroll **is** the animation clock — no timed controller.
- **Bottom panel** (`BottomActionPanel`, all entry screens) — height, 300ms:
  opens `easeOutCubic`, closes `easeInCubic`. Opening over the keyboard starts
  at the keyboard's height and subtracts what it still covers, so the form
  never grows back mid-way. Content is laid out at full height and uncovered,
  not squeezed; swapping it cross-fades in 200ms. Instant when the system asks
  for reduced motion.
- **Category drill-down** — levels cross-fade in 200ms. The tree is loaded once, so
  changing level never waits.
- **Entry "Next" button** — makes room beside "Save" with `AnimatedSize`, 200ms
  `easeOutCubic`.
- **Transaction saved** — `light` haptic + success toast.
- **FAB press** — `PressableScale` (see §5).
- **Analytics section-FAB drag** (`_SectionFab`) — vertically the button follows the
  finger ever more slowly, up to 28 px; horizontally it goes with it 1:1 across the
  screen and only resists beyond either side. A spring (damping 0.8, stiffness 420)
  takes it home, or to its new side from where the finger left it, at its speed.
  Past the 24px arm threshold it scales to 1.12 (120ms easeOut), its icon
  cross-fades (120ms) to the **target** section's, and each change of target, or of
  side, gives a `selection` haptic. A cancelled gesture changes nothing.
  While armed, a centred floating preview card (`_SectionPreviewCard`) fades +
  scales in (`AnimatedSwitcher`, 140ms, 0.9→1) over the body showing the target
  section's icon (40) + name: `surface` fill (auto light/dark), hairline
  `borderSoft`, `radiusPanel` 24, `AppShadows.card`.
- **Coin stacks** (`MonthStacks`) — rise once, the first time Analytics shows
  figures: 1000 ms, each stack 80 ms after the one before, easeOutExpo.
- **Motion tokens** (`AppDimens`): `animFast 200ms`, `animNormal 300ms`,
  `animCurve easeOutCubic`.

---

## 8. Scope / conventions

- Never encode style as magic numbers at call sites — add or reuse a token
  (`AppColors`, `AppSemanticColors`, `AppDataColors`, `AppDimens`, `AppSpacing`,
  `AppShadows`) or a `TextTheme` slot.
- Forest green for actions; other live color on section headers, categories,
  money and data viz.
- Buttons are flat. Light effects belong to `ForestSurface`, `MonthStrip` and the
  canut figures. No figures on entry screens or forms: speed comes first.
- Both themes must be handled — go through the `ThemeExtension`s.
- Code comments in English.
