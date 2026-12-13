# UI Strings & Casing Specification

This specification provides the authoritative, zero-edge-case rules governing all user-facing copy across applications, desktop shells, and system interfaces. Any engineer or AI agent reading these rules must be able to deterministically produce identical, consistent copy across five core dimensions: **casing**, **punctuation**, **phrasing**, **formatting**, and **tooltip usage**.

---

## 1. Capitalization & Casing

### 1.1 The Universal Sentence Case Rule
Every user-facing string in the interface—without exception—must use **sentence case**. Capitalize only the first letter of the string (or sentence), proper nouns, and recognized acronyms.
- **Buttons & actions**: `Save`, `Discard`, `Add item`, `Select all`, `Clear`, `Cancel`, `Sync now`, `Connect`, `Restart`
- **Navigation, headers & titles**: `Home`, `Archive`, `Trash`, `Settings`, `Edit profile`, `Item details`, `Sort by`, `Color and theme`, `Control center`, `Notifications`
- **Input hints & labels**: `Search`, `Title`, `Email address`, `Password`, `Add label`, `Server URL`, `Auth token`, `Filter apps`
- **Dialog titles & prompts**: `Reset settings?`, `Delete item?`, `Discard changes?`, `Shut down?`, `Log out?`
- **Menu items & options**: `Move to trash`, `Delete forever`, `Last updated`, `Export data`, `Do not disturb`, `Night light`
- **Status & notifications**: `Item moved to trash`, `Changes saved`, `Permission denied`, `Sync disabled`, `Connected`, `Charging`

**Strictly Forbidden:**
- **Title case**: `Save Changes`, `Account Settings`, `Stop & Save`, `Color & Theme`, `Do Not Disturb`, `Shut Down`
- **All caps**: `ALL ITEMS`, `RESET`, `OK`, `SAVE`, `CPU`, `WIFI` (except formal acronyms listed below)
- **Mixed or mid-sentence capitals**: Never capitalize words mid-sentence unless they are proper nouns (`Google Drive`, `Wayland`) or acronyms (`URL`, `CPU`).

### 1.2 Proper Nouns, Brands & Acronyms
- **Product & App Names**: Application and brand names are proper nouns and remain capitalized.
- **Third-Party Brands & Protocols**: Capitalize brand names and technical standards per official branding (`Google Drive`, `GitHub`, `Markdown`, `Bluetooth`, `Wi-Fi`, `Wayland`, `PipeWire`).
- **Standard Acronyms**: Keep conventional all-caps (`URL`, `ID`, `PIN`, `PDF`, `API`, `CPU`, `GPU`, `RAM`, `SSD`, `IP`, `DNS`, `VPN`, `OSD`, `HDR`).

---

## 2. Punctuation Rules

### 2.1 Periods
- **Titles, headers, tabs, action buttons, chips, menu items, and single-line tooltips**: Never end with a period.
  - *Correct*: `Settings`, `Add item`, `Discard`, `Format text`, `Clear all`
  - *Incorrect*: `Settings.`, `Add item.`, `Discard.`
- **Single-line status messages, toasts, snackbars, and OSDs**: Omit trailing periods.
  - *Correct*: `Item moved to trash`, `Saved to device`, `Nothing selected`, `Volume muted`
  - *Incorrect*: `Item moved to trash.`, `Saved to device.`
- **Multi-sentence descriptions or dialog body copy**: Every complete grammatical sentence must end with a period.
  - *Example*: `This will permanently delete all local items and cached data. This action cannot be undone.`

### 2.2 Question Marks
- Confirmation dialog titles and inline prompts that ask a direct question must end with a question mark.
  - *Correct*: `Reset settings?`, `Discard unsaved changes?`, `Delete item permanently?`, `Restart system?`
  - *Incorrect*: `Reset settings`, `Are you sure you want to delete this item`
- Question marks must never appear on buttons, tooltips, or menu triggers (the action button must be `Reset`, not `Reset?`).

### 2.3 Ellipses (`...` or `…`)
- **Action Triggers, Buttons & Menus**: Never use ellipses on buttons or menu items, even if a dialog, popup, or sheet opens (use `Export`, `Import`, `Settings`, `Wi-Fi settings`, not `Export...`).
- **Input Hints & Placeholders**: Omit ellipses from input placeholders. Prefer clean noun or verb hints (`Search`, `Search apps`, `Title`, `Email`, `Find in page`, `Add tag`, not `Search...`, `Title...`).

### 2.4 Exclamation Marks
- **Zero tolerance**: Exclamation marks (`!`) are forbidden across all UI strings, alerts, confirmations, toasts, and errors. Maintain a calm, neutral, professional tone.
  - *Incorrect*: `Welcome!`, `Saved successfully!`, `Error!`, `Battery low!`
  - *Correct*: `Welcome`, `Changes saved`, `Could not save changes`, `Battery low`

### 2.5 Ampersands vs. Words
- Always spell out `and` in UI strings (`Color and theme`, `Stop and save`, `Sound and display`). Never use `&` unless it is part of an official external trademark.

---

## 3. Phrasing & Tone

### 3.1 Brevity & Neutrality
- Remove conversational filler and artificial politeness:
  - Say `Reset settings?`, not `Are you sure you want to reset your settings?`
  - Say `Delete item?`, not `Do you really want to delete this item?`
  - Say `Shut down?`, not `Are you sure you want to turn off your computer?`
- Use calm, objective descriptions rather than alarmist language.

### 3.2 Action Buttons & Dialog Choices
- **Dismissive button**: Always use `Cancel` for modal confirmations (never `No` or `Close` on a confirmation dialog). Use `Dismiss` exclusively for clearing non-modal notifications or banners.
- **Affirmative button**: Always use an explicit, affirmative verb reflecting the exact action (`Reset`, `Delete`, `Discard`, `Save`, `Remove`, `Restart`, `Shut down`, `Log out`). Ambiguous terms like `OK` or `Yes` are strictly forbidden.
- **Bulk clearance**: Use `Clear all` for clearing notification lists, search history, or active queues.

### 3.3 Error & Exception Messages
- Describe what happened plainly and objectively without assigning blame or exposing raw internal stack traces.
- Pattern:
  - If an action failed with a reason: `Could not <action>: <reason>` or `Failed to <action>: <reason>`
  - Examples: `Could not load data: $error`, `Failed to export items: $error`, `Could not connect to network: $error`, `Could not play audio: $error`
- If an operation was blocked due to a missing prerequisite: state the prerequisite directly (`Storage permission denied`, `Cannot submit empty form`, `No items to export`, `Bluetooth adapter unavailable`).

### 3.4 Empty States
- State plainly what is missing or what appears in the empty container:
  - **Container pattern**: `<Entities> appear here` (`Your items appear here`, `Archived items appear here`, `Pinned widgets appear here`)
  - **Search / filter pattern**: `No matching <entities>` (`No matching results`, `No matching apps`)
  - **Live feed / system state pattern**: `No <entities>` or `Nothing <gerund>` (`No notifications`, `No Wi-Fi networks found`, `No Bluetooth devices`, `Nothing playing`)

### 3.5 Standard Terminology & Placeholders
- **General action verbs**:
  - Options menu trigger: `More options`
  - Item insertion: `Add item`, `Add row`, `Add column`
  - Item deletion: `Delete item`, `Delete row`, `Delete column`, `Remove`
  - Moving & managing: `Move to trash`, `Restore`, `Delete forever`, `Archive`
- **System, session & connectivity terms**:
  - Power & session: `Lock`, `Log out`, `Suspend`, `Hibernate`, `Restart`, `Shut down`
  - Connectivity: `Wi-Fi`, `Ethernet`, `Bluetooth`, `Airplane mode`, `Hotspot`, `Connect`, `Disconnect`, `Forget network`
  - System toggles & media: `Do not disturb`, `Night light`, `Screen share`, `Output device`, `Input device`, `Mute`, `Unmute`
- **Input placeholders**: Clean noun or verb phrases:
  - Common fields: `Title`, `Description`, `Name`, `Email`
  - Search & filter: `Search`, `Search apps`, `Find in page`
  - Metadata & credentials: `Add tag`, `Password`, `Confirm password`, `Server URL`, `Auth token`

---

## 4. Formatting & Technical Data

### 4.1 Dimensional, Telemetry & Compact Units
- **Standard spaced units**: Separate numbers and multi-letter/layout units with a single space:
  - Layout & typography: `2 dp`, `4 dp`, `8 dp`, `16 dp`, `12 pt`, `16 px`
  - Frequency, power & latency: `2.4 GHz`, `5 GHz`, `3200 MHz`, `15 W`, `12 ms`
- **Attached compact symbols**: Omit the space for single-character symbolic units in compact readouts and bars:
  - Percentages & temperatures: `100%`, `78%`, `42°C`, `98°F`

### 4.2 File Sizes, Storage & Throughput
- Format byte quantities and transfer rates with a single space before the standard binary/metric prefix:
  - Sizes: `512 B`, `24 kB`, `4.8 MB`, `1.2 GB`, `1.0 TB`
  - Rates: `120 kB/s`, `14.5 MB/s`, `1.2 Gbps`
  - Never omit the space (`24 kB`, not `24kB`).

### 4.3 Time, Clocks & Durations
- **Single durations**: Format as `m:ss` or `h:mm:ss` with zero-padded seconds (`0:42`, `3:05`, `1:15:30`).
- **Playback / progress position counters**: `<current> / <total>` with spaces around the slash (`0:15 / 1:30`).
- **Compact bar / status clocks**: Use 24-hour time (`14:30`) or abbreviated weekday + 24-hour time (`Tue 14:30`) without a trailing period.
- **Full timestamps**: Format dates with abbreviated 3-letter month, day, 4-digit year, and 24-hour time without trailing period (`Jan 15, 2026, 14:30`).

### 4.4 Counters, Progress & Overflows
- **Search matches**: `<current>/<total>` without spaces (`1/5`, `0/0`).
- **Selection & workspace counters**: `$current/$total` without spaces (`3/10`, `2/5`).
- **Overflow indicators**: `+ <count> more` (`+ 2 more`, `+ 5 more`).

### 4.5 Technical Inputs & Network Endpoints
- Network labels: `Server URL`, `Auth token`, `IP address`, `Subnet mask`, `Gateway`.
- Default endpoint placeholder: `https://api.example.com`.

---

## 5. Tooltip Decision Framework

Tooltips provide accessibility and discoverability for icon-only controls. Superfluous tooltips create visual clutter and cognitive overhead.

### 5.1 When a Tooltip is REQUIRED
1. **Icon-only buttons and controls**: Every standalone icon-only button, status bar module, or interactive icon with no visible text label must have a descriptive, sentence-case tooltip.
   - Examples: `Undo`, `Redo`, `Sort items`, `Add item`, `More options`, `Back`, `Play`, `Pause`, `Filter`, `Notifications`, `Control center`
2. **Dynamic state toggles**: When an icon button changes behavior based on state, the tooltip must dynamically describe the action that will occur upon activation (or current state for passive indicators):
   - Pin toggle: `Pin` when unpinned, `Unpin` when pinned. Multi-selection: `Pin all` when none pinned, `Pin remaining` when some pinned, `Unpin all` when all pinned.
   - Archive toggle: `Archive` when active, `Unarchive` when in archive.
   - Selection toggle: `Select all` when none selected, `Select remaining` when partially selected, `Deselect all` when all selected.
   - Audio & mic toggles: `Mute` when active, `Unmute` when muted; `Mute microphone` / `Unmute microphone`.
   - Connectivity toggles: `Turn on Wi-Fi` / `Turn off Wi-Fi`; `Turn on Bluetooth` / `Turn off Bluetooth`.
   - Obscured input toggle: `Show password` / `Hide password`, `Show token` / `Hide token`.
   - Search clear button: `Clear search`.

### 5.2 When a Tooltip is FORBIDDEN
1. **Labeled buttons, chips, and list rows**: Any control with a visible textual label must not duplicate its label as a tooltip.
2. **Text fields and inputs**: Do not put tooltips on inputs where a visible placeholder or label already describes them.
3. **Non-interactive elements**: Never put tooltips on passive text, status chips, or static icons (unless displaying expanded telemetry on hover in a desktop bar).
4. **Self-evident actions with confirmation**: Avoid redundant tooltips that describe self-evident modal prompts.

### 5.3 Phrasing Guidelines for Tooltips
- Must be a concise imperative verb phrase or noun label (1 to 3 words).
  - *Correct*: `Delete item`, `Previous match`, `Format text`, `Close`, `Add tag`, `Next track`, `Mute audio`
  - *Incorrect*: `This button deletes the current item`, `Click to search`, `Done!`, `Delete` (when ambiguous)
- Sentence case, no trailing punctuation.
