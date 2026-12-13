# Change Log

## 2026.12.13+75

- **Viewing without sign in**: Added the ability to browse events (without any additional information) without having to sign in.
- **Backend changes**: Updated how the application is deployed
- **Update Dependencies**

## 2026.12.6+60

- **Events Date Filter**: Added a date range picker to the Events list (defaulting to today onward with no end date) so volunteers can hide past tournaments by default or browse older events and custom date ranges.
- **Change Log**: Added an in-app Change Log screen accessible from Settings and `/changelog` with release search and filtering.
- **Calendar Export**: Added iCal (`.ics`) calendar export for events you have volunteered for.
- **Privacy Policy & Version Info**: Added the Privacy Policy screen (`/privacy`) and Settings version/server debug info card.
- **Events Calendar View**: Added a monthly Calendar view (`/calendar`) alongside the Events list with multi-day tournament spans.
- **Update Dependencies**

## 2026.11.29+52

- **VEX Events Links**: Fixed broken event page links to `events.vex.com`.

## 2026.11.28+51

- **Bottom Navigation & URL Routing**: Switched to a bottom navigation bar (`Admin`, `Events`, `Profile`, `Settings`) with clean browser path URLs (`/`, `/calendar`, `/profile`, `/admin`, `/settings`, `/event/<SKU>`).
- **Settings Screen**: Added Appearance theme switcher (Device, Light, Dark), About Volunteering guides, GitHub source link, and Contact Us dialog.

## 2026.11.25+44

- **Expanded Volunteer Roles**: Added additional official VEX volunteer roles and favourite role preferences.
- **UI Improvements**: Improved layout and error messaging across the app.

## 2026.11.24+28

- **Admin Portal**: Added in-app Admin Portal for generating, sharing, tracking, and revoking one-time volunteer invite codes.

## 2026.11.21+21

- **Renamed to RoboVolunteers**: Rebranded to RoboVolunteers at `robovolunteers.link`.

## 2026.11.16+17

- **Event Loading & Auth Improvements**: Added clear error states when events fail to load, improved OTP email delivery, and removed UK-only messaging restrictions.

## 2026.11.3+12

- **Google Sign-In & Production Auth**: Added Continue with Google alongside 6-digit Email OTP login and persistent sessions.

## 2026.10.31+7

- **Event Filters & Privacy Isolation**: Updated event filters and isolated volunteer contact details from public rosters.

## 2026.9.9+3

- **Initial Release**: Launched with invite-only sign-in, volunteer qualification profiles, VEX Events browsing, and event volunteer rosters.
