# Google Calendar adapter (agenda, read-only)

- Tool: the session's Google Calendar connector (MCP). Auth: connector connected in the app. `auth_failed` -> tell the user to connect Google Calendar in the app's connector settings; the week runs without the agenda (all work hours free) only if the user says so.
- Calendar: `week.calendar` in the user config (calendar id), default the primary calendar.
- Read only. This adapter never creates, updates, deletes or responds to an event. Any of those is out of scope for the kit.

| Operation | Implementation | Output |
|---|---|---|
| `list_events` | connector tool that lists events in a time range (`timeMin`/`timeMax` = interval, single events expanded) | `{start, end, busy, title?}[]`: `busy` = not transparent/free and not declined by the user; `title` only when `week.show_event_titles: true`, else omitted. Never descriptions, attendees, locations or links |

All-day events: busy only if marked busy. Times are converted to the user's time zone (connector's calendar time zone) before planning.
