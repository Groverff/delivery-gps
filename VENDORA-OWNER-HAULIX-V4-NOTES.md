# VENDORA Owner — Haulix-inspired UI Upgrade V4

## Source of truth
This upgrade is applied to the original `delivery-gps-fix13` project supplied in this conversation.
The two React/Next.js dashboard archives were inspected as visual and interaction references only.
No React/Next.js application code, dependency tree, routing, or mock business data was copied into the Flutter app.

## Design analysis translated into Flutter
- Vision UI: dark glass surfaces, restrained purple/teal accents, high-contrast KPI hierarchy, compact sparkline use, and clear visual grouping.
- Materio: consistent card rhythm, predictable spacing, clear section hierarchy, status chips, readable list density, and focused action menus.
- Haulix reference: operations-first information architecture, live-status emphasis, compact activity review, and quick access to operational actions.

## Applied changes
1. Reworked the owner theme tokens to a charcoal / violet / teal palette while retaining legacy color constant names to preserve compatibility with existing owner and shared widgets.
2. Updated dashboard cards to use layered charcoal surfaces, subtle gradients, fine borders, and softer elevation.
3. Removed repeated navigation destinations from the command menu:
   - Dashboard, workers, customers, products remain in the primary bottom dock.
   - Live map remains the central dock action.
   - The command menu now contains only secondary management tools: remote orders, invoices, offers, partner club, QR portal, shop reminders, delivery issues, and settings.
4. Removed duplicate orders and invoices shortcuts from the dashboard header; those destinations remain available in the command menu and relevant contextual alerts.
5. Removed the repeated workers list from the dashboard because worker management already has a dedicated primary tab and the KPI remains visible in the dashboard overview.
6. Replaced the redundant map quick action with a remote-orders shortcut; the map remains available in the primary dock.
7. Removed the repeated global PulseStrip from every secondary ScreenFrame to reduce duplicated status information and reclaim vertical space. The primary shell retains its global live strip.
8. Standardized screen framing and card surfaces so changes apply consistently to existing owner screens, forms, filters, and detail views.
9. Bumped the owner app package version to `1.2.0+2`.

## Data integrity
- No database schema, Supabase migration, business calculation, API endpoint, or persisted record format was intentionally changed.
- Dashboard values continue to come from the existing AppState and its real synced/local cached data.
- No placeholder business metrics or fabricated activity rows were added.

## Validation status
- Archive integrity and source-file presence were checked.
- Static source checks were run for modified Dart files.
- Flutter SDK is not available in this execution environment, so `flutter analyze` and Android APK build have not been run here.
- The project’s existing GitHub Actions Flutter build workflow remains the intended build path from Termux.
